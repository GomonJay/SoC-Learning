# NPU / SoC RTL 学习进度

目标是掌握 NPU / SoC RTL 设计。路线按技术模块排列，结合协议阅读、SystemVerilog 设计、自检仿真和波形复盘。学习时间和每次学习的内容由你安排，以完成的实验和验收项记录进度。

| 模块 | 学习重点 | 实战产出 |
| --- | --- | --- |
| 1 | AMBA 总线与接口 | APB3 寄存器与译码、AXI4-Lite 控制与桥接、AXI4-Stream 缓冲、AXI4 读突发、AHB 流水与接口属性 |
| 2 | SRAM、同步 FIFO、双口存储、缓冲与吞吐 | SRAM 行为模型、参数化 FIFO 及满空边界测试 |
| 3 | CDC、复位释放、单比特同步、握手和异步 FIFO | 脉冲跨域握手、异步 FIFO 及独立时钟 TB |
| 4 | 流水线、反压、时序约束、setup / hold | 多级 ready/valid 流水线与关键路径分析 |
| 5 | DMA 搬运、AXI burst、地址边界、流与存储的连接 | 简化 DMA 数据通路与缓冲，测量有效带宽 |
| 6 | NPU / SoC 小型集成和设计评审 | CSR 控制、DMA、FIFO、流水线算子组成的小子系统，交付地址表、时序图和回归结果 |

## 当前学习 · BenEaterSV

先看 `LDA`、`ADD` 和 `OUT`，对照 Vivado 波形定位取指和结果写回。 [BenEaterSV 中文讲义](cpu/beneatersv/VIVADO.md)

## AMBA 模块进度

回到 AMBA 时，下一项是四外设波形复盘。先看 A 的 `CONFIG` 写怎样结束，再看 B 的 `STATUS` 读怎样启动。 [打开四外设波形练习](apb3/multi-peripheral/README.md#4-对照实测波形)

[AMBA 学习计划](AMBA.md)包含控制路径、数据路径、Vivado 实验和验收清单。

| 学习主题 | 状态 |
| --- | --- |
| [APB3 单外设](apb3/single-peripheral/README.md) | 已学习 |
| [APB3 四外设](apb3/multi-peripheral/README.md) | 下一项 |
| [AXI4-Lite](axi4-lite/README.md) | 待开始 |
| [AXI4-Lite 转 APB3 桥](apb3/multi-peripheral-with-bridge/README.md) | 待开始 |
| [AXI4-Stream 与一拍弹性缓冲](axi4-stream/README.md) | 待开始 |
| [AXI4 读突发](axi4/README.md) | 待开始 |
| [AHB-Lite](ahb-lite/README.md) | 待开始 |
| [AHB5（AMBA 5）](ahb5/README.md) | 待开始 |
| [经典 AHB（AMBA 2）](ahb/AMBA2-AHB.md) | 待开始 |

### APB3 验收记录

2026-11-25 开始。课程基准使用 Icarus Verilog 12.0 编译并通过 12 笔自检传输。两张时序图已与仿真 VCD 对照。 [基准日志](apb3/single-peripheral/results/iverilog.log) · [仿真波形](apb3/single-peripheral/waves/apb.vcd)

2026-11-26 切换到 Vivado 2026.1 XSim，基准仍通过 12 笔。学习顺序是先在 Vivado 里辨认无等待的 `CONTROL` 写入和完成沿，后续再看 `CONFIG` 等待。 [Vivado 操作步骤](apb3/single-peripheral/README.md#用-vivado-xsim-看波形) · [XSim 日志](apb3/single-peripheral/results/xsim.log)

2026-11-27 根据仿真日志定位到 Behavioral Simulation 启动了 RTL 顶层。相同源码改用 Testbench 顶层复跑，12 笔自检通过。学习者工程待切换顶层并重跑。

- [ ] 能手画无等待和两拍等待的 APB 传输，逐拍标注 `PSEL/PENABLE/PREADY` 和完成沿。
- [ ] 独立跑通自检仿真，说明等待期间 `config_o` 的值，以及它在哪个边沿更新。
- [ ] 将 `CONFIG` 等待周期从 2 改成 1，预测完成沿并修改 TB 预期值，保留一次通过的运行记录。
- [ ] 能解释同一外设背靠背访问与 `PSLVERR` 的采样条件。

单外设已学习。独立复写、自检输出和波形说明可以逐项补到上面的验收记录。跑完四外设波形后，用 AXI4-Lite 复用熟悉的 CSR 语义，重点看 `AW` 和 `W` 如何分开到达，以及如何保证一次写只更新一次寄存器。
