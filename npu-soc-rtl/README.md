# NPU / SoC RTL 学习进度

目标是胜任 NPU / SoC RTL 设计。计划用 6 个月，每周 8～10 小时，结合协议阅读、SystemVerilog 设计、自检仿真和波形复盘。每月先安排 4 个学习周，日历中多出的时间用于复盘和补做实验。

| 月份 | 学习重点 | 实战产出 |
| --- | --- | --- |
| 1 | W1 APB、W2 AXI4-Lite、W3 AXI4、W4 AXI4-Stream | NPU 寄存器块、AXI4-Lite CSR 接口、AXI4 burst 波形与 TB、流接口反压练习 |
| 2 | SRAM、同步 FIFO、双口存储、缓冲与吞吐 | SRAM 行为模型、参数化 FIFO 及满空边界测试 |
| 3 | CDC、复位释放、单比特同步、握手和异步 FIFO | 脉冲跨域握手、异步 FIFO 及独立时钟 TB |
| 4 | 流水线、反压、时序约束、setup / hold | 多级 ready/valid 流水线与关键路径分析 |
| 5 | DMA 搬运、AXI burst、地址边界、流与存储的连接 | 简化 DMA 数据通路与缓冲，测量有效带宽 |
| 6 | NPU / SoC 小型集成和设计评审 | CSR 控制、DMA、FIFO、流水线算子组成的小子系统，交付地址表、时序图和回归结果 |

## 本月进度

[第一月完整计划](MONTH01.md)包含四周时间分配、Vivado 实验和验收清单。

| 周次 | 课题 | 学习者状态 | 实际用时 |
| --- | --- | --- | --- |
| W1 | [APB3 与 NPU 寄存器块](week01-apb/README.md) | 已开课，待实操与验收 | 待记录 |
| W2 | [AXI4-Lite](week02-axi4-lite/README.md) | 待开始 | — |
| W3 | [AXI4](week03-axi4/README.md) | 待开始 | — |
| W4 | [AXI4-Stream](week04-axi4-stream/README.md) | 待开始 | — |

### W1 验收记录

2026-11-25 开始。课程基准使用 Icarus Verilog 12.0 编译并通过 12 笔自检传输。两张时序图已与仿真 VCD 对照。当前用时与掌握度待学习者反馈。 [基准日志](week01-apb/single-peripheral/results/iverilog.log) · [仿真波形](week01-apb/single-peripheral/waves/apb.vcd)

2026-11-26 切换到 Vivado 2026.1 XSim，基准仍通过 12 笔。学习顺序是先在 Vivado 里辨认无等待的 `CONTROL` 写入和完成沿，后续再看 `CONFIG` 等待。 [Vivado 操作步骤](week01-apb/single-peripheral/README.md#用-vivado-xsim-看波形) · [XSim 日志](week01-apb/single-peripheral/results/xsim.log)

2026-11-27 根据仿真日志定位到 Behavioral Simulation 启动了 RTL 顶层。相同源码改用 Testbench 顶层复跑，12 笔自检通过。学习者工程待切换顶层并重跑。

- [ ] 能手画无等待和两拍等待的 APB 传输，逐拍标注 `PSEL/PENABLE/PREADY` 和完成沿。
- [ ] 独立跑通自检仿真，说明等待期间 `config_o` 的值，以及它在哪个边沿更新。
- [ ] 将 `CONFIG` 等待周期从 2 改成 1，预测完成沿并修改 TB 预期值，保留一次通过的运行记录。
- [ ] 能解释同一外设背靠背访问与 `PSLVERR` 的采样条件。

每次学习后记录实际用时、完成的检查项、仿真输出和卡点。W2 复用同一份 CSR 寄存器表，重点看 AXI4-Lite 的 `AW` 和 `W` 为什么可以在不同周期到达，以及如何保证一次写只有一次副作用。
