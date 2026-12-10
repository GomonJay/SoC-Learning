# AXI4-Lite 控制寄存器

在同一套 NPU 控制寄存器前实现一个 AXI4-Lite 外设。沿用 APB3 实验的 `CONTROL`、`STATUS`、`CONFIG` 和启动脉冲语义。这个实验主要看写地址与写数据怎样独立握手，以及寄存器如何只更新一次。

## 先跑通基准实验

- [SystemVerilog RTL](axi4lite_npu_regs.sv) · [自检 Testbench](tb_axi4lite_npu_regs.sv)
- [Vivado XSim 日志](results/xsim.log) · [Icarus Verilog 日志](results/iverilog.log)
- [完整 VCD](waves/axi4lite.vcd) · [WaveJSON](waves/write-order-timing.json) · [Vivado 波形布局](vivado/axi4lite.wcfg)

在 Vivado RTL 项目中，把 **axi4lite_npu_regs.sv** 加入 **Design Sources**，把 **tb_axi4lite_npu_regs.sv** 加入 **Simulation Sources**，并把 **tb_axi4lite_npu_regs** 设为仿真顶层。运行 **Run Behavioral Simulation**，点 **Run All** 后在控制台找 `PASS`。应能在 **Scopes** 看到 Testbench 和它下面的 `dut`。若波形一直是 `X/Z`，先对照 [APB 的仿真顶层排查](../apb3/single-peripheral/README.md#用-vivado-xsim-看波形)。

也可以在已配置 Vivado 命令行环境的 Windows PowerShell 中，从本实验目录运行。工作路径使用英文。

```powershell
xvlog -sv axi4lite_npu_regs.sv tb_axi4lite_npu_regs.sv
xelab -debug typical -s axi4lite work.tb_axi4lite_npu_regs
xsim axi4lite -tclbatch vivado/run.tcl -wdb vivado/axi4lite.wdb
Set-Location vivado
xsim axi4lite.wdb -gui -view axi4lite.wcfg
```

### 从实测波形看一笔传输

![从基准仿真 VCD 提取的时序图](waves/write-order-timing.svg)

这是一次 W 先到的 CONTROL 写。195 ns 的上升沿接收 W，215 ns 接收 AW，225 ns 使用已暂存的两份数据提交写入并产生启动脉冲。235 ns、245 ns 两个上升沿遇到 `BREADY=0`，`BVALID` 继续保持；255 ns 完成 B 握手。注意 TB 在各通道握手后会改变原端口上的值，RTL 依靠暂存值正确提交。基准自检通过 **8 笔写、11 笔读、1 个启动脉冲**。

## 理论与手画波形

- 认识五条通道 `AW`、`W`、`B`、`AR`、`R`。每条通道在 `ACLK` 上升沿采到 `VALID && READY` 时传输。发送方有数据时独立于 `READY` 置位 `VALID`，并保持 `VALID` 和有效负载直到握手。
- 写出三条时间线：AW 先到、W 先到、两者同拍。每例都让 `BREADY=0` 两拍，标出地址和数据分别被接收的沿，以及写响应被接收的沿。再画一笔 `AR → R`，在 `RREADY=0` 时标出需要保持的信号。
- 读一遍 `WSTRB`，算出初值 `0x11223344`、`WDATA=0xAABBCCDD`、`WSTRB=0101` 时每个字节来自哪里。 [Arm AXI 规范，A3 和 B1](https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf?hash=6325311012DDADF238C35A6C0FD734E520754F82&la=en&revision=71bd7c57-2ed7-487b-bc3e-68c4ab56fa5f)

## SystemVerilog 设计

本例模块名 `axi4lite_npu_regs`，单时钟、32 位数据，读写各允许一笔在途。写端分别暂存已握手的 AW 地址和 W 数据及掩码。凑齐两者后提交一次写操作，随后保持 `BVALID/BRESP` 直到响应握手。读端在 AR 握手时取寄存器快照，保持 `RVALID/RDATA/RRESP` 直到 R 握手。同一上升沿发生读快照与同地址写提交时，本实验定义读到旧值。

| 偏移 | 访问约定 |
| --- | --- |
| `0x00 CONTROL` | bit 0 为使能，bit 1 写 1 产生单拍启动。低字节 `WSTRB[0]=0` 时两位均无写副作用 |
| `0x04 STATUS` | bit 0 反映 `busy_i`，写入返回 `SLVERR` |
| `0x08 CONFIG` | RW，逐字节按 `WSTRB` 合并；有效可写地址上全零 strobe 是一次成功的空写 |
| 其他地址 | 本地未实现或未对齐偏移返回 `SLVERR` |

## 自检 TB 与 Vivado

仿真顶层为 `tb_axi4lite_npu_regs`。在上升沿分别记下各通道握手，比较数据、响应以及 `start_o` 的脉冲次数。

| 用例 | 检查 |
| --- | --- |
| AW 先、W 先、同拍 | 每对 AW/W 产生一个 B 响应，每次合法启动写只触发一次 |
| B 或 R 反压 | `VALID` 和响应负载在等待期间保持；释放 READY 后只被接收一次 |
| 部分写、全零 strobe | CONFIG 逐字节合并；对 CONTROL 的未选中字节没有启动脉冲 |
| 复位后读、STATUS 忙闲 | 读回值符合寄存器语义 |
| 写只读、读未映射 | 对应通道返回 `SLVERR`，受保护的寄存器保持原值 |

## 波形复盘与验收

- [ ] 从一段 W 先到的波形指出 AW、W、写提交和 B 握手的时序。
- [ ] 能回答为什么只在 `AWVALID && WVALID` 同拍时执行写入会漏处理已分开握手的地址或数据。
- [ ] 提交 RTL、TB、通过日志和一张标出 B 或 R 反压的波形。

如果想多练一项，可以加入同时读写同一偏移的用例，确认本实验定义的读旧值语义，并说明这个约定属于寄存器块。

做完 AW/W 分开握手和 B 响应反压后，用桥接版本把它连回熟悉的 APB3。完成这条控制路径后，进入 AXI4-Stream 的一拍缓冲。 [桥接实验](../apb3/multi-peripheral-with-bridge/README.md) · [AXI4-Stream 实验](../axi4-stream/README.md)

[返回 AMBA 学习计划](../AMBA.md)
