# AHB-Lite · NPU 寄存器外设

[AHB 家族学习路线](../ahb/README.md) · [传输和突发模式速查](../ahb/TRANSFER-MODES.md) · [下一项 AHB5](../ahb5/README.md)

用熟悉的 `CONTROL`、`STATUS`、`CONFIG` 寄存器练习 AHB-Lite。这个实验采用一个主设备和一个外设，支持 32 位对齐的单拍访问。先看地址期和数据期怎么重叠，再看等待和错误如何延长数据期。 [Arm AMBA 3 AHB-Lite 规范](https://documentation-service.arm.com/static/64258237314e245d086bc8c6)

## 一笔访问分成两个阶段

**地址期**送出 `HADDR`、`HWRITE`、`HTRANS` 等控制。上升沿同时采到 `HSEL=1`、`HTRANS[1]=1`、`HREADY=1` 时，外设就接收本笔的地址和控制。

**数据期**处理上一拍保存下来的请求。写访问从 `HWDATA` 取数，读访问从 `HRDATA` 返回数据。这时总线上的 `HADDR` 已经可以是下一笔的地址。一次正常完成的上升沿可以同时完成旧数据期和接收新地址期。 [Arm 规范 §3.1–3.2](https://documentation-service.arm.com/static/64258237314e245d086bc8c6#page=31)

下表对应自检开始时的三笔背靠背访问。每列是对应上升沿采到的信号。

| 信号或事件 | 25 ns | 35 ns | 45 ns |
| --- | --- | --- | --- |
| `HADDR/HWRITE` | `0x00/1` | `0x04/0` | `0x00/0` |
| `HWDATA` | — | `0x0000_0003` | — |
| `HRDATA` | — | — | `0x0000_0000`（此时 `busy_i=0`） |
| `HREADY` | 1 | 1 | 1 |
| 地址期 | 接收 CONTROL 写 | 接收 STATUS 读 | 接收 CONTROL 读 |
| 数据期 | — | 提交 CONTROL 写 | 完成 STATUS 读 |

35 ns 如果拿当前的 `HADDR=0x04` 去写，就会把上一笔的 `HWDATA` 配到错误的寄存器。RTL 在 25 ns 把 `0x00` 存入 `data_addr`，35 ns 用旧的 `data_addr` 完成 CONTROL 写，同时锁存新的 STATUS 地址。

## 本实验用到的信号

方向以寄存器外设为准。

| 信号 | 方向 | 用法 |
| --- | --- | --- |
| `HCLK` / `HRESETn` | 输入 | 上升沿采样，低有效复位。 |
| `HSEL` | 输入 | 地址译码后的外设片选，随地址期送入。 |
| `HREADY` | 输入 | 总线进度。为 1 的上升沿可以接收新地址，也可以结束当前数据期。 |
| `HTRANS[1:0]` | 输入 | `00` IDLE、`01` BUSY、`10` NONSEQ、`11` SEQ。高位为 1 表示有效传输。本例处理 NONSEQ 单拍，SEQ 作为超出实验范围的访问报错。 |
| `HADDR[31:0]` / `HWRITE` | 输入 | 地址期的字节地址和读写方向，`HWRITE=1` 表示写。 |
| `HSIZE[2:0]` / `HBURST[2:0]` | 输入 | 地址期的每拍大小和突发类型。本例接受 `HSIZE=3'b010`（4 字节）和 `HBURST=3'b000`（SINGLE）。 |
| `HWDATA[31:0]` | 输入 | 数据期的写数据。普通等待周期中，主设备保持它。 |
| `HRDATA[31:0]` | 输出 | 数据期的读数据，在成功完成沿被主设备采样。 |
| `HREADYOUT` | 输出 | 外设的数据期进度。本实验只有一个外设，TB 直接将它接回 `HREADY`。多外设系统由互连按数据期归属选择响应。 |
| `HRESP` | 输出 | 0 表示 OKAY，1 表示 ERROR。ERROR 占两个周期。 |

## 寄存器、等待和错误

| 字节地址 | 寄存器 | 行为 |
| --- | --- | --- |
| `0x00` | CONTROL | bit 0 保存使能，bit 1 写 1 产生一拍 `start_o`，读回时 bit 1 为 0。 |
| `0x04` | STATUS | bit 0 反映 `busy_i`，写入返回 ERROR。 |
| `0x08` | CONFIG | 32 位读写，两拍等待后完成。 |

在自检的 CONFIG 写入中，95 ns 和 105 ns 两个上升沿采到 `HREADY=0`、`HRESP=0`。外设保持锁存的 CONFIG 地址，主设备保持当前写数据和下一笔 STATUS 的地址与控制。115 ns 的上升沿采到 `HREADY=1`，CONFIG 写入和 STATUS 地址接收同时发生。

未映射地址、非对齐地址、写 STATUS、超出本例范围的大小和突发类型都返回 ERROR。第一拍 `HRESP=1/HREADYOUT=0`，第二拍 `HRESP=1/HREADYOUT=1`。自检在 185 ns 采到第一拍 ERROR 后，把下一笔的 `HTRANS` 改为 IDLE，195 ns 的完成沿只结束错误访问。 [Arm 规范 §5.1.3](https://documentation-service.arm.com/static/64258237314e245d086bc8c6#page=59)

从 APB3 接过来看，APB 用 `PSEL/PENABLE` 标记同一笔访问的 Setup 和 Access，AHB-Lite 的地址线上则可能已经出现下一笔地址。读 RTL 时先分清当前地址期和正在完成的数据期。

## 在 Vivado 中运行

1. 把 [ahb_lite_npu_regs.sv](ahb_lite_npu_regs.sv) 加入 **Design Sources**。
2. 把 [tb_ahb_lite_npu_regs.sv](tb_ahb_lite_npu_regs.sv) 加入 **Simulation Sources**，设 `tb_ahb_lite_npu_regs` 为仿真顶层。
3. 执行 **Run Behavioral Simulation → Run All**。先确认控制台有 `PASS`。在波形中对照总线上的 `haddr` 和 `dut/data_addr`，再看 `hwdata`、`hready`、`hresp` 和 `config_o`。

从本目录运行命令行仿真时，脚本会同时导出 VCD 和 Vivado 波形布局。 [AMD XSim VCD 指南](https://docs.amd.com/r/2023.2-English/ug900-vivado-logic-simulation/Using-the-Value-Change-Dump-Feature)

```powershell
xvlog -sv ahb_lite_npu_regs.sv tb_ahb_lite_npu_regs.sv
xelab -debug typical -s ahb_lite work.tb_ahb_lite_npu_regs
xsim ahb_lite -tclbatch vivado/run.tcl -wdb vivado/ahb_lite.wdb
xsim vivado/ahb_lite.wdb -gui -view vivado/ahb_lite.wcfg
```

[基准自检日志](results/xsim.log) · [实测 VCD](waves/ahb_lite.vcd) · [Vivado 波形布局](vivado/ahb_lite.wcfg)

## 学习验收

- [ ] 从波形找出地址已经变成下一笔、写数据仍属于上一笔的上升沿。
- [ ] 标出 CONFIG 等待的两个沿和真正写入的沿。
- [ ] 标出 ERROR 的两拍，解释为什么第一拍 `HREADY=0`。
- [ ] 把 CONFIG 等待改成一拍，先预测完成沿，再修改 TB 的预期并重新运行。
