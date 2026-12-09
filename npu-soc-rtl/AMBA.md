# 模块 1 · AMBA 总线与接口

按 APB3、AHB-Lite、AXI4-Lite、AXI4、AXI4-Stream 的主题顺序学习。每个主题包括协议阅读、手画时序、RTL、自检仿真和波形复盘，可按自己的安排分段完成。做完一项后用实验产出和验收清单判断进度。

| 顺序 | 课题 | 用 NPU 场景理解 | 最小验收 |
| --- | --- | --- | --- |
| 1 | [APB3](apb3/README.md) | CPU 配置 NPU 寄存器 | 在 Vivado 确认 TB 为顶层并跑通原版；指出 55 ns 的写入沿和 `CONFIG` 的两个等待沿 |
| 2 | [AHB-Lite](ahb-lite/README.md) | CPU 以流水方式访问 NPU 寄存器 | 验证地址期和数据期重叠、CONFIG 两拍等待和两拍 ERROR |
| 3 | [AXI4-Lite](axi4-lite/README.md) | 软件经地址映射读写同一套 CSR | 验证 AW 先到、W 先到和同时到；阻塞 B/R 通道时结果保持稳定 |
| 4 | [AXI4](axi4/README.md) | DMA 从内存读取一段张量数据 | 验证四拍 INCR、数据停顿、最后一拍和 4 KiB 边界 |
| 5 | [AXI4-Stream](axi4-stream/README.md) | DMA 输出接到 NPU 算子输入 | 在包尾反压下验证数据、字节使能和包尾标记，测量连续吞吐 |

## Vivado 实验流程

1. 把 RTL 加入 **Design Sources**，把 TB 加入 **Simulation Sources**。在 **Simulation Settings** 把 **Simulation top module name** 设为当前实验的 TB 模块名。
2. 运行 **Run Behavioral Simulation**。先检查控制台的通过或失败信息，再到 **Scopes** 核对 TB 顶层及其下的 DUT。
3. 用 XSim 波形先找时钟、复位、握手，再检查地址、数据、计数器或状态。若输入整段显示 `Z`，先排查顶层和端口连线。 [AMD Vivado 仿真设置](https://docs.amd.com/r/2026.1-English/ug900-vivado-logic-simulation/Using-Simulation-Settings)
4. 每个主题可以保留一段最能说明问题的波形、一次自检日志，以及一句对失败原因或传输时机的解释。各实验目录均附基准 RTL、TB、实际波形和 Vivado 仿真记录。先运行基准，再按验收清单修改。

学习 APB3 时，先读 [APB 信号入门](apb3/APB-SIGNALS.md)，再从无等待的 `CONTROL` 写入开始。在原版仿真中先比较 45 ns 的 Setup 和 55 ns 的完成沿，再看 135 ns、145 ns 的等待和 155 ns 的写入。读懂基准之后，再把 `CONFIG` 改成一拍等待并同时修改 TB 的预期。第一次进 Vivado 若看到全 `X/Z`，用 [APB3 的顶层检查步骤](apb3/single-peripheral/README.md#用-vivado-xsim-看波形) 排查。

## 模块验收

- [ ] 能分别手画 APB 两拍等待、AHB-Lite 地址期和数据期重叠、AXI4-Lite 的 AW/W 分离、AXI4 四拍读取、AXI4-Stream 包尾停顿，并标出有效传输的上升沿。
- [ ] 每个主题至少有一份自检通过日志和一段能解释的 XSim 波形，能够在对应实验中定位一次失败。
- [ ] 能画出控制路径和数据路径：CPU 到寄存器，DRAM 到 DMA，DMA 到计算流水线。能解释接口在哪停、哪组数据需要保持。
- [ ] 用 AXI4 与 AXI4-Stream 的停顿波形各指出一处适合放缓冲的位置，写下要保存的数据和控制位。后续把这些场景带到 SRAM 与同步 FIFO 实验。

## 学习记录

| 学习主题 | 自检证据 | 波形或卡点 | 状态 |
| --- | --- | --- | --- |
| APB3 | [XSim 课程基准](apb3/single-peripheral/results/xsim.log) | 已定位仿真顶层配置问题，个人工程待重跑 | 进行中 |
| AHB-Lite | [XSim 课程基准](ahb-lite/results/xsim.log) | 待记录 | 待开始 |
| AXI4-Lite | [XSim 课程基准](axi4-lite/results/xsim.log) | 待记录 | 待开始 |
| AXI4 | [XSim 课程基准](axi4/results/xsim.log) | 待记录 | 待开始 |
| AXI4-Stream | [XSim 课程基准](axi4-stream/results/xsim.log) | 待记录 | 待开始 |

[返回学习路线与总进度](README.md)
