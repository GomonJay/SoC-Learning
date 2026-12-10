# AXI4 读突发

从 DMA 读取张量的角度学习 AXI4。实践做一个小型读请求器，对接 TB 中的内存响应模型，用同一份数据检查地址、拍计数和反压。写通道先读规范和画波形。

## 先跑通基准实验

- [SystemVerilog RTL](axi4_read_burst.sv) · [自检 Testbench](tb_axi4_read_burst.sv)
- [Vivado XSim 日志](results/xsim.log) · [Icarus Verilog 日志](results/iverilog.log)
- [完整 VCD](waves/axi4.vcd) · [WaveJSON](waves/read-burst-timing.json) · [Vivado 波形布局](vivado/axi4.wcfg)

在 Vivado RTL 项目中，把 **axi4_read_burst.sv** 加入 **Design Sources**，把 **tb_axi4_read_burst.sv** 加入 **Simulation Sources**，并把 **tb_axi4_read_burst** 设为仿真顶层。运行 **Run Behavioral Simulation**，点 **Run All** 后在控制台找 `PASS`。应能在 **Scopes** 看到 Testbench 和它下面的 `dut`。若波形一直是 `X/Z`，先对照 [APB 的仿真顶层排查](../apb3/single-peripheral/README.md#用-vivado-xsim-看波形)。

也可以在已配置 Vivado 命令行环境的 Windows PowerShell 中，从本实验目录运行。工作路径使用英文。

```powershell
xvlog -sv axi4_read_burst.sv tb_axi4_read_burst.sv
xelab -debug typical -s axi4 work.tb_axi4_read_burst
xsim axi4 -tclbatch vivado/run.tcl -wdb vivado/axi4.wdb
Set-Location vivado
xsim axi4.wdb -gui -view axi4.wcfg
```

### 从实测波形看一笔传输

![从基准仿真 VCD 提取的时序图](waves/read-burst-timing.svg)

这是从 `0x0FF0` 发起的四拍读取。85 ns、95 ns 因 `ARREADY=0` 保持地址，105 ns 完成 AR 握手。四个实际接收 R 拍的上升沿为 **115、125、155、185 ns**。第三拍和尾拍都被下游阻塞了两个上升沿，拍计数保持。185 ns 接收尾拍，`done_o` 随后拉高一拍。基准自检覆盖 **8 个用例**，包含末拍错误和 `RLAST` 错位。

## 理论与手画波形

- 画一笔 `AR → R` 四拍读。在 `ARREADY=0` 和第三拍 `RREADY=0` 时画出稳定区间，标记真正被接收的四个 R 握手与最后一拍 `RLAST`。
- 计算 `INCR` 地址。32 位数据、四拍读取时 `ARLEN=3`、`ARSIZE=2`、`ARBURST=INCR`，地址依次增加 4 字节。4 KiB 边界检查覆盖传输的最后一个字节。
- 对照写突发。写数据的最后一拍用 `WLAST`，一次写突发对应一个 B 响应。读侧每拍携带 `RRESP`，最后一拍用 `RLAST`。了解 ID 与多笔在途的用途。 [Arm AXI 规范，A3 和 A5](https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf?hash=6325311012DDADF238C35A6C0FD734E520754F82&la=en&revision=71bd7c57-2ed7-487b-bc3e-68c4ab56fa5f)

## SystemVerilog 设计

本例模块名 `axi4_read_burst`。基础范围是单时钟、32 位对齐、固定 ID、一次仅一笔在途，支持 1 拍和 4 拍 INCR 读取。请求接受后保存地址与长度，AR 在握手前保持。检查本地请求的对齐和 4 KiB 边界，非法请求在本地报告错误。合法请求的数据送给一个带 `valid/ready` 的下游，允许 R 通道在下游有接收能力时握手。

只在 `RVALID && RREADY` 时推进拍计数。每次 R 握手都核对 `RLAST` 是否与拍计数一致，接收最后一拍后报告完成。若收到错误的 `RRESP`，记下事务失败并继续接收剩余 R 拍，最终向调用方报告错误。请求端使用 `req_valid_i/req_ready_o`，`req_four_beats_i` 决定长度。每个已握手的 R 拍都会送到下游，包括错误拍；事务状态由同时有效的 `done_o/error_o` 报告。TB 对错位 `RLAST` 保持约定的拍数以验证检测逻辑。与完整 AXI4 IP 连接时，读地址可选属性由集成封装按目标接口绑定，源 RTL 专注于练习所需的读通道。

## 自检 TB 与 Vivado

仿真顶层为 `tb_axi4_read_burst`。用小数组或按地址生成确定值的函数模拟内存，驱动 `ARREADY` 和 R 通道。用测试端的队列或计数器比较实际接收顺序。

| 用例 | 检查 |
| --- | --- |
| 1 拍与 4 拍 | `ARLEN` 分别为 0 和 3，响应数据与参考地址序列一致 |
| AR 延迟、R 反压 | 地址和控制在等待 AR 握手时保持；R 停顿时计数与完成标志正确 |
| 4 KiB 临界地址 | 四拍读取 `0x0FF0` 合法，最后一个字节在 `0x0FFF`；从 `0x0FF4` 开始会跨界，未发出 AR |
| 某一拍返回错误 | 剩余拍继续握手，最后报告事务失败 |

## 波形复盘与验收

- [ ] 画出一笔四拍读，标出每个实际接收沿和最后一拍。
- [ ] 能给出 `ARLEN`、`ARSIZE`、四拍地址和两个 4 KiB 边界样例的结论。
- [ ] 提交 RTL、TB、通过日志和一张含 R 反压的波形，写下读返回遇到下游停顿时可能需要缓冲的位置。

如果想多练一项，可以给内存模型增加可重复的随机空拍和下游反压，并记录接收 4 拍共用了多少周期。

读突发验收后，进入 AHB 家族专题。先跑 AHB-Lite 的单外设仿真，再学习 AHB5 和经典 AHB。 [下一项 AHB 家族](../ahb/README.md)

[返回 AMBA 学习计划](../AMBA.md)
