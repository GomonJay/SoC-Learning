# 第一周 · APB3 与 NPU 控制寄存器

CPU 可以通过总线给 NPU 写配置、发启动命令、读状态。本周用 Testbench 模拟 APB 请求方，用一个寄存器块实现响应方。例子假定控制寄存器与 `busy_i` 同属 `PCLK` 时钟域，地址是桥接器映射后的 32 位本地字节偏移。

```text
实际连接     CPU → 片上互连 → APB 桥 → NPU 控制寄存器 → enable / start
实验连接     Testbench ──── APB3 ────→ apb_npu_regs ← busy
```

[先读 APB 信号入门](APB-SIGNALS.md)。逐个认识 APB3 的 10 个信号、驱动方向和采样时机，再做下面的 RTL 实验。

读完单外设 RTL 后，可以继续做 [APB3 四外设实验](multi-peripheral/README.md)，练习地址译码、独立片选和响应选择。

## 1. 理论｜先找完成沿

| 驱动方 | 信号 | 用途 |
| --- | --- | --- |
| 请求方 | `PSEL`, `PENABLE` | 选择外设、标记 Access |
| 请求方 | `PADDR`, `PWRITE`, `PWDATA` | 地址、读写方向、写数据 |
| 响应方 | `PREADY`, `PRDATA`, `PSLVERR` | 是否完成、读数据、错误响应 |
| 时钟与复位 | `PCLK`, `PRESETn` | 上升沿采样、低有效复位 |

**Setup 固定一拍。** 请求方拉高 `PSEL`，保持 `PENABLE=0`，同时给出地址与方向，写事务还给出写数据。下一拍进入 Access。

**Access 至少一拍。** `PSEL=PENABLE=1` 时，`PREADY=0` 表示继续等待。请求方保持 `PSEL/PENABLE/PADDR/PWRITE`，写时还保持 `PWDATA`。当 `PSEL && PENABLE && PREADY` 在 `PCLK` 上升沿同时为 1，事务完成，读方在这个沿采样 `PRDATA` 和 `PSLVERR`，写方在这个沿采样 `PSLVERR`。`PREADY` 在 Setup 的取值不影响阶段推进。

**下一笔可以紧接着开始。** 同一个外设背靠背访问时，`PSEL` 可以保持为 1，`PENABLE` 需要拉低一个周期让下一笔进入 Setup。零等待传输占用 2 个周期，插入 2 拍等待后占用 4 个周期。共享 APB 上，某外设 `PSEL=0` 时仍可能看到发往其他外设的 `PENABLE=1`，所以本地逻辑同时检查两者。

参阅 Arm 规范 §3.1 写、§3.3 读、§3.4 错误响应、§4.1 状态转换。APB3 引入 `PREADY` 与 `PSLVERR`，APB4 加入 `PSTRB` 和 `PPROT`。本练习采用 APB3 的整字访问。 [Arm AMBA APB Protocol Specification（IHI 0024E）](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3)

### APB4 和 APB5 什么时候学

第一周先学 APB3。看波形时，先能指出哪一拍是 Setup、哪几拍在等待、哪个上升沿完成传输。APB4 和 APB5 的扩展功能按下面的顺序补。

- **APB4 的 `PSTRB` 优先补。** 32 位总线上，`PSTRB=4'b0001` 只写最低字节。先记住按字节写入的概念，第二周学 AXI4-Lite 的 `WSTRB` 时会动手验证。
- **APB4 的 `PPROT` 遇到权限需求时再学。** 它携带访问保护属性。涉及安全域、特权访问或互连权限检查时，再结合接口规格深入。
- **APB5 等项目需要时再学。** 对接带低功耗唤醒、用户自定义属性或接口奇偶校验的 IP 时，再查相应信号和时序。

## 2. 波形｜对照读写和两拍等待

![CONTROL 无等待写读](waves/control-timing.svg)

先写 `CONTROL=0x3`，完成沿更新 `enable_o=1`，同时产生一个 `PCLK` 周期的 `start_o` 脉冲。随后 `PSEL` 继续为 1，`PENABLE` 拉低一拍建立读事务，读回 `0x1`。bit 1 表示写一触发，读时返回 0。

![CONFIG 带两拍等待的写读](waves/config-timing.svg)

| `CONFIG` 写阶段 | Setup | Wait 1 | Wait 2 | Complete |
| --- | --- | --- | --- | --- |
| `PSEL / PENABLE / PREADY` | `1 / 0 / 0` | `1 / 1 / 0` | `1 / 1 / 0` | `1 / 1 / 1` |
| 该周期的上升沿 | 装入等待计数 2 | 计数减到 1 | 计数减到 0 | 写入 `config_o` |

计数在 145 ns 的上升沿后减到 0，`PREADY` 随即变高。145 ns 上升沿采样到的还是低值。**155 ns 的上升沿**才完成写入，`config_o` 在沿后更新。`CONFIG` 读也经过两个等待周期，读方在 195 ns 取数。两张图的信号值已与仿真对照，斜纹遮住了相反方向的数据。 [原始 VCD](waves/apb.vcd)

## 3. RTL｜把完成条件接到副作用上

| 偏移 | 寄存器 | 本实验语义 |
| --- | --- | --- |
| `0x00` | `CONTROL` | bit 0 保存使能，bit 1 写 1 产生单拍启动脉冲，其他位读 0。启动脉冲与 `busy_i` 无联锁 |
| `0x04` | `STATUS` | bit 0 反映同步输入 `busy_i`，其余位读 0。写访问返回错误 |
| `0x08` | `CONFIG` | 32 位读写，读和写各插入两拍等待 |

在 [RTL](apb_npu_regs.sv) 里依次找四段逻辑。

1. 地址译码比较完整字节偏移。未实现和非对齐地址均以错误完成。
2. 等待计数器在 `CONFIG` 的 Setup 沿装载，只在 Access 等待沿递减。总线阶段由请求方的 `PSEL/PENABLE` 表达，响应方据此译码并生成 `PREADY`。
3. `PSLVERR` 只在最后一个 Access 周期有效。这里约定非法写没有副作用。Arm 规范将错误写是否改变外设状态交给外设定义。 [Arm APB 规范 §3.4](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=25)
4. 合法写只有在 `PSEL && PENABLE && PREADY` 成立的上升沿更新寄存器或触发脉冲。若只用 `PSEL && PENABLE`，带等待的写会在等待沿提前执行，并可能执行多次。

## 4. Testbench 与仿真｜先让检查器告诉你哪一拍错了

[自检 Testbench](tb_apb_npu_regs.sv) 在下降沿驱动请求，上升沿检查 `PREADY/PSLVERR/PRDATA` 并统计等待拍数。对寄存器和启动脉冲，在非阻塞赋值更新后检查新值。它覆盖复位值、无等待读写、启动脉冲、`STATUS` 的忙闲变化、`CONFIG` 两拍等待、背靠背访问、只读写入与非法地址错误。

### 用 Vivado XSim 看波形

本实验在 Vivado 2026.1 XSim 中通过了 12 笔自检。先将 `apb_npu_regs.sv` 加入 Vivado RTL 项目的 **Design Sources**，将 `tb_apb_npu_regs.sv` 加入 **Simulation Sources**，把 `tb_apb_npu_regs` 设为仿真顶层。然后选择 **Run Simulation → Run Behavioral Simulation**，点击 **Run All**。右键需要观察的信号可加入波形窗口。 [AMD Vivado 仿真指南](https://docs.amd.com/r/en-US/ug900-vivado-logic-simulation/Running-the-Vivado-Simulator) · [XSim 仿真结果](results/xsim.log)

也可以在已配置 Vivado 命令行环境的 Windows PowerShell 中，从本实验目录运行以下命令。建议使用英文工作路径。最后两行打开生成的 WDB，并加载已排序的 [WCFG 波形布局](vivado/apb_week1.wcfg)。 [AMD 打开已保存波形的说明](https://docs.amd.com/r/en-US/ug900-vivado-logic-simulation/Opening-a-Previously-Saved-Simulation-Run)

```powershell
xvlog -sv apb_npu_regs.sv tb_apb_npu_regs.sv
xelab -debug typical -s apb_week1 work.tb_apb_npu_regs
xsim apb_week1 -tclbatch vivado/run.tcl -wdb vivado/apb_week1.wdb
Set-Location vivado
xsim apb_week1.wdb -gui -view apb_week1.wcfg
```

第一次打开波形，点 **Zoom Fit**，再放大 40～60 ns。先看 `pclk`、`psel`、`penable` 和 `pready`。40～50 ns 是 Setup，50～60 ns 是 Access，55 ns 上升沿完成 `CONTROL` 写入。接着看 `pwdata=0x00000003` 和 55 ns 后的 `start_o` 脉冲。


如果 `busy_i` 始终为 `Z`，寄存器输出一直是 `X`，检查 **Settings → Simulation → Simulation top module name**。应设为 `tb_apb_npu_regs`。关闭当前仿真后重跑，在 **Scopes** 确认顶层是 `tb_apb_npu_regs`，其下有 `dut`。原版仿真在 306 ns 打印 `PASS: 12 APB transfers checked` 并结束。 [AMD Vivado 仿真设置](https://docs.amd.com/r/2026.1-English/ug900-vivado-logic-simulation/Using-Simulation-Settings)

### 用 Icarus Verilog 运行

在 `week01-apb` 目录用 Icarus Verilog 运行以下命令。`iverilog` 和 `vvp` 可放在 `PATH`，也可用各自的完整路径。 [Icarus Verilog 安装文档](https://steveicarus.github.io/iverilog/usage/installation.html)

```powershell
iverilog -g2012 -Wall -s tb_apb_npu_regs -o apb.vvp apb_npu_regs.sv tb_apb_npu_regs.sv
vvp apb.vvp
gtkwave apb.vcd
```

第三条命令需要 GTKWave，也可以用支持 VCD 的其他波形工具打开 `apb.vcd`。把 `pclk`、`psel`、`penable`、`pready`、`pwrite`、`paddr`、`pwdata`、`prdata`、`pslverr`、`start_o` 和 `config_o` 加到同一视图。用游标先标最后一个等待沿，再标完成沿，观察 `config_o` 在两个沿之后分别是什么值。

基准用 Icarus Verilog 12.0 执行，实际自检通过 12 笔。`err=1` 的三笔是预期错误用例。无效读使用 `err` 作为检查条件。 [完整仿真日志](results/iverilog.log)

```text
t=55 ns WR addr=00000000 wait=0 err=0 data=00000003
t=75 ns RD addr=00000000 wait=0 err=0 data=00000001
t=155 ns WR addr=00000008 wait=2 err=0 data=12345678
t=195 ns RD addr=00000008 wait=2 err=0 data=12345678
t=215 ns WR addr=00000004 wait=0 err=1 data=ffffffff
PASS: 12 APB transfers checked
```

## 5. 本周 8～10 小时

| 时间 | 做什么 | 留下什么 |
| --- | --- | --- |
| 2 小时 | 阅读 Arm 规范的传输和状态章节，手画 0 与 2 个等待周期 | 两张标出完成沿的时序图 |
| 2 小时 | 对照地址表读 RTL，自己写出 `complete` 与寄存器写入条件 | 带注释的逻辑草图 |
| 2 小时 | 跑 TB，读 VCD，逐项检查正常读写、等待、错误 | 仿真输出和写入时刻 |
| 2 小时 | 将 `CONFIG` 由两拍等待改为一拍。先预测完成沿，再改 TB 并运行 | 修改前后的等待拍数和回归结果 |
| 可选 1～2 小时 | 试着制造提前写入的 bug，观察哪条检查先报错，再恢复并重跑 | 一条失败信息和对应原因 |

第一次学习先做一道题。保留 `CONFIG` 写的 Setup 采样沿在 125 ns，把设计改成只等待一拍。写出每个上升沿采样到的 `PSEL/PENABLE/PREADY`，并预测 `config_o` 的更新时刻。将答案、实际用时和仿真结果填入 [学习路线与进度](../README.md)。

[返回第一月计划](../MONTH01.md)
