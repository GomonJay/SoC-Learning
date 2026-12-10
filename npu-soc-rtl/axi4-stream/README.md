# AXI4-Stream 与反压

做一个 AXI4-Stream 单拍弹性缓冲，用来连接 NPU 里的数据生产者和计算单元。读懂一拍数据什么时候入缓冲、什么时候出缓冲，以及包尾在反压下如何保存。

## 先跑通基准实验

- [SystemVerilog RTL](axis_elastic_buffer.sv) · [自检 Testbench](tb_axis_elastic_buffer.sv)
- [Vivado XSim 日志](results/xsim.log) · [Icarus Verilog 日志](results/iverilog.log)
- [完整 VCD](waves/axis.vcd) · [WaveJSON](waves/packet-tail-timing.json) · [Vivado 波形布局](vivado/axis.wcfg)

在 Vivado RTL 项目中，把 **axis_elastic_buffer.sv** 加入 **Design Sources**，把 **tb_axis_elastic_buffer.sv** 加入 **Simulation Sources**，并把 **tb_axis_elastic_buffer** 设为仿真顶层。运行 **Run Behavioral Simulation**，点 **Run All** 后在控制台找 `PASS`。应能在 **Scopes** 看到 Testbench 和它下面的 `dut`。若波形一直是 `X/Z`，先对照 [APB 的仿真顶层排查](../apb3/single-peripheral/README.md#用-vivado-xsim-看波形)。

也可以在已配置 Vivado 命令行环境的 Windows PowerShell 中，从本实验目录运行。工作路径使用英文。

```powershell
xvlog -sv axis_elastic_buffer.sv tb_axis_elastic_buffer.sv
xelab -debug typical -s axis work.tb_axis_elastic_buffer
xsim axis -tclbatch vivado/run.tcl -wdb vivado/axis.wdb
Set-Location vivado
xsim axis.wdb -gui -view axis.wcfg
```

### 从实测波形看一笔传输

![从基准仿真 VCD 提取的时序图](waves/packet-tail-timing.svg)

10 字节包的尾拍在 125 ns 进入缓冲，135 ns、145 ns 的上升沿遇到下游反压。这两拍里输出的 `TDATA`、`TKEEP=0011`、`TLAST=1` 都保持。155 ns 交付包尾，同时接收下一个包的第一拍；下一拍在 165 ns 输出。基准自检通过 **8 拍、4 个包**，也检查了连续输入时每拍出队的情况。

## 理论与手画波形

- 画 `TVALID` 先到、`TREADY` 先到、输出停顿三种时序。双方在 `ACLK` 上升沿同时看到 `TVALID && TREADY` 时，传输一拍。发送端已有数据时应能在 `TREADY=0` 时置位 `TVALID`，并保持 `TVALID` 和有效负载到握手。
- 用 32 位 `TDATA` 发送 10 个有效字节。三拍的 `TKEEP` 为 `1111`、`1111`、`0011`，第三拍的 `TLAST=1`。给第三拍加入两拍反压，标出真正交付包尾的沿。 [Arm AXI-Stream 规范，第 2 章](https://documentation-service.arm.com/static/64819f1516f0f201aa6b963c)

## SystemVerilog 设计

本例模块名 `axis_elastic_buffer`，单时钟，缓冲一拍 32 位数据与对应的 `TKEEP/TLAST`。复位清空缓冲。输出有效而下游未准备好时，保持 `m_axis_tvalid` 和所有输出负载。缓冲为空或本拍输出会被接收时，允许上游发送；同拍出队和入队时留下新数据。这个基本设计有一条从下游 READY 到上游 READY 的组合路径，留到后续流水线与时序课分析。

## 自检 TB 与 Vivado

仿真顶层为 `tb_axis_elastic_buffer`。用期望队列保存每个已进入缓冲的 `{TDATA,TKEEP,TLAST}`，每次输出握手按顺序比较并出队。

| 用例 | 检查 |
| --- | --- |
| 不停顿的连续输入 | 填充后每周期可接收并输出一拍，队列无丢拍、重拍或乱序 |
| 缓冲已满，下游停顿 | 上游看到反压；输出有效信号和负载保持稳定 |
| 包尾停顿、最后一拍部分字节 | `TKEEP=0011` 和 `TLAST=1` 同数据一起保持，包尾只交付一次 |
| 两个连续包与源端空拍 | 包尾数和包内有效字节数吻合，空拍不产生伪传输 |

## 波形复盘与验收

- [ ] 从真实波形标出一次同拍入队、出队和一次包尾停顿。
- [ ] 分别数连续传输与加入反压时的有效出队拍数，记录观察窗口的拍数以及 `输出握手次数 / 观察周期数`。
- [ ] 提交 RTL、TB、通过日志和含包尾反压的波形。能解释这个缓冲为什么需要连同 `TKEEP/TLAST` 保存。

如果想多练一项，可以串接两个缓冲，观察反压何时传回源，区分填充延迟与稳态吞吐。把结论带到后续的同步 FIFO 实验。

完成单拍缓冲的反压检查后，进入 AXI4 读突发，练习用同样的握手思路判断 R 通道每拍什么时候被接收。 [下一项 AXI4 读突发](../axi4/README.md)

[返回 AMBA 学习计划](../AMBA.md)
