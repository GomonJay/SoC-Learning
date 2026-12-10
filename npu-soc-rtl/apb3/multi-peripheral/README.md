# APB3 进阶实验 · 四外设

这个实验在上游 APB 和四个外设之间放一个地址译码与响应选择模块。A、B、C、D 都复用之前的 [APB3 寄存器块](../rtl/apb_npu_regs.sv)，各实例分别维护自己的状态。先认地址区间，再顺着片选找到一个外设，最后追踪这次访问的响应返回哪里。

```text
                          ┌── PSEL[0] ──> A · apb_npu_regs ──┐
                          ├── PSEL[1] ──> B · apb_npu_regs ──┤
上游 PSEL/PADDR ──> 地址译码 ─┼── PSEL[2] ──> C · apb_npu_regs ──┼──> 响应选择 ──> 上游
                          └── PSEL[3] ──> D · apb_npu_regs ──┘       ↑
                                             未映射地址本地响应 ──────┘
```

## 1. 地址区间和片选

| 实例 | 上游字节地址区间 | `psel_targets[3:0]` | CONTROL / STATUS / CONFIG 地址 |
| --- | --- | --- | --- |
| A | `0x0000_0000–0x0000_0FFF` | `0001` | `0x0000 / 0x0004 / 0x0008` |
| B | `0x0000_1000–0x0000_1FFF` | `0010` | `0x1000 / 0x1004 / 0x1008` |
| C | `0x0000_2000–0x0000_2FFF` | `0100` | `0x2000 / 0x2004 / 0x2008` |
| D | `0x0000_3000–0x0000_3FFF` | `1000` | `0x3000 / 0x3004 / 0x3008` |

[译码和响应选择模块](apb_decoder_mux.sv) 的 `NUM_PERIPHERALS` 默认是 4。每个外设占连续的 4 KiB 窗口，窗口从地址 0 起依次排列。译码比较完整的 `PADDR[31:12]`，低 12 位零扩展后成为外设本地偏移。比如访问 `0x0000_3008` 时，片选是 `1000`，D 收到本地偏移 `0x08`。四个窗口共享布局，各自保存自己的 CONFIG；四路忙闲输入也分别映射到各实例的 STATUS。

## 2. 请求和响应怎样路由

[四外设封装](apb_four_peripherals.sv) 用 SystemVerilog `generate` 实例化四份寄存器块。公共的 `PCLK`、`PRESETn`、`PENABLE`、`PWRITE`、`PWDATA` 和本地地址接到四路，分别用独立片选选通。复用其他 APB 外设时，可以沿用这组译码和响应选择端口。

**片选从 Setup 就要有效。** 原来的寄存器块在选中的 Setup 沿装载 CONFIG 等待计数，所以上游 `PSEL=1` 时，译码直接根据地址给片选。比如 A 在 Access 等待时，B、C、D 也会看到公共 `PENABLE=1`，但各自片选为 0。 [Arm APB 规范 §2.1、§3.1 和 §4.1](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=16)

返回方向通过一个组合多路选择器，把选中实例的 `PREADY`、`PRDATA`、`PSLVERR` 一起送回上游。访问 A 的 CONFIG 时，上游跟随 A 的 `PREADY` 等待两拍。A 完成后，可以马上为 B 发起 Setup。上游 `PSEL` 可持续为 1，下游片选从 `0001` 切到 `0010`，`PENABLE` 在新 Setup 拉低一拍。

| 地址或阶段 | 本实验的响应 |
| --- | --- |
| 合法外设、合法寄存器 | 转发该实例的 `PREADY/PRDATA/PSLVERR`，包括它要求的等待周期。 |
| 合法外设、非法本地访问 | 该实例仍被选中，错误由它返回。例如写 A 的只读 STATUS。 |
| 未映射地址，例如 `0x0000_4000` | 下游片选全为 0。译码模块在第一个 Access 周期返回 `PREADY=1`、`PSLVERR=1`、`PRDATA=0`。 |
| 上游 `PSEL=0` | 下游片选和三个上游响应均为 0。 |

地址映射和默认错误响应是本实验的集成约定。APB 完成和错误采样都发生在 `PSEL && PENABLE && PREADY` 成立的上升沿。 [Arm APB 规范 §3.4](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=25)

## 3. 用 Vivado 跑自检

把三个 RTL 文件加入 Vivado 的 **Design Sources**，再把 [自检 Testbench](tb_apb_four_peripherals.sv) 加入 **Simulation Sources**。

- [复用的单外设 RTL](../rtl/apb_npu_regs.sv)
- [可参数化的译码与响应选择](apb_decoder_mux.sv)
- [四外设封装](apb_four_peripherals.sv)

把 `tb_apb_four_peripherals` 设为**仿真顶层**，选择 **Run Behavioral Simulation → Run All**。在 **Scopes** 展开 `tb_apb_four_peripherals → dut`，查看四路片选和局部地址。控制台出现 `PASS` 后再看波形。 [Vivado XSim 日志](results/xsim.log) · [Icarus Verilog 日志](results/iverilog.log)

已配置 Vivado 命令行时，也可以在本目录运行。WDB 由 XSim 生成，仓库提供已排序的布局。 [AMD 打开保存波形的说明](https://docs.amd.com/r/en-US/ug900-vivado-logic-simulation/Opening-a-Previously-Saved-Simulation-Run)

```powershell
xvlog -sv ../rtl/apb_npu_regs.sv apb_decoder_mux.sv apb_four_peripherals.sv tb_apb_four_peripherals.sv
xelab -debug typical -s apb_multi work.tb_apb_four_peripherals
xsim apb_multi -tclbatch vivado/run.tcl -wdb vivado/apb_multi.wdb
Set-Location vivado
xsim apb_multi.wdb -gui -view apb_multi.wcfg
```

## 4. 对照实测波形

![A 等待后完成写入，下一笔访问切到 B](waves/peripheral-switch.svg)

图中每列标出一次 `PCLK` 上升沿。用 Vivado 游标读握手条件时，查看上升沿前已稳定的信号值。

| 上升沿 | 下游片选 | 发生的事 |
| --- | --- | --- |
| **65 ns** | `0001` | A 的 CONFIG 写进入 Setup，上游地址和本地偏移都是 `0x0008`。 |
| **75、85 ns** | `0001` | A 的 `PREADY=0`，上游也等待。地址和片选保持。 |
| **95 ns** | `0001` | A 的 CONFIG 写完成。 |
| **105、115 ns** | `0010` | 新 Setup 访问 `0x1004`；B 看到本地偏移 `0x04`，115 ns 返回 STATUS = 1。 |
| **125、135 ns** | `0001` | 再回到 A 的 `0x0004`，135 ns 返回 STATUS = 0。 |

两次切换里，上游 `PSEL` 一直为 1。对照 `PENABLE` 拉低的两段和 `psel_targets` 的变化，就能找出下一笔 Setup。读数据行的斜纹表示写传输时可以忽略 `PRDATA`。

基准自检通过 **22 笔传输**，涵盖四个实例的独立状态、跨外设背靠背访问、等待期间片选保持、外设返回的错误和未映射地址的默认错误。

[完整 VCD](waves/apb_multi.vcd) · [WaveJSON 源文件](waves/peripheral-switch.json) · [Vivado 波形布局](vivado/apb_multi.wcfg)

## 5. 做一次小修改

先预测把译码器的 `NUM_PERIPHERALS` 改成 3 后，访问 `0x2008` 和 `0x3008` 各会怎样。接着新建一个三外设封装，调整片选向量、端口数组和实例数量，复用同一份译码器与寄存器块。补一条自检，确认原来 D 的地址走本地错误响应。

做完四外设波形练习后，先掌握 AXI4-Lite 的地址、数据和响应握手，再回来看桥如何发起 APB 访问。 [下一项 AXI4-Lite](../../axi4-lite/README.md) · [后续桥接实验](../multi-peripheral-with-bridge/README.md)

[返回 APB3 学习总览](../README.md)
