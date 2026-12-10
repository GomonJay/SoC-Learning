# 模块 1 · AMBA 总线与接口

先走控制路径，再走数据路径。最后进入 [AHB 家族专题](ahb/README.md)。每个主题按自己的进度完成，以波形和自检结果验收。

- **控制路径**从 APB3 单外设走到四外设、AXI4-Lite 和 APB3 桥。
- **数据路径**先用 AXI4-Stream 的单拍弹性缓冲练握手与反压，再用 AXI4 读突发理解 DMA 怎样从内存取数。
- **AHB**以动手顺序学习 AHB-Lite、AHB5、经典 AHB。

| 顺序 | 课题 | 用 NPU 场景理解 | 最小验收 |
| --- | --- | --- | --- |
| 1 | [APB3 单外设](apb3/single-peripheral/README.md) | CPU 配置 NPU 寄存器 | 指出 `CONTROL` 写入沿、`CONFIG` 的两个等待沿和读数据采样沿 |
| 2 | [APB3 四外设](apb3/multi-peripheral/README.md) | 一个 APB 入口访问多个外设 | 在 95–115 ns 波形中追踪 A 到 B 的切换，说明片选、局部地址和响应来源 |
| 3 | [AXI4-Lite](axi4-lite/README.md) | 软件经地址映射读写同一套 CSR | 验证 AW 先到、W 先到和同时到，检查 B/R 响应在反压下保持稳定 |
| 4 | [AXI4-Lite 转 APB3 桥](apb3/multi-peripheral-with-bridge/README.md) | 软件通过 AXI 配置 APB 外设 | 从 AW/W 握手追到 APB 完成沿和 B 响应，指出 CONFIG 的两拍等待 |
| 5 | [AXI4-Stream 与一拍弹性缓冲](axi4-stream/README.md) | NPU 算子通过流接口接收数据 | 找到输入和输出的握手沿，验证包尾停顿时数据、`TKEEP` 和 `TLAST` 保持 |
| 6 | [AXI4 读突发](axi4/README.md) | DMA 从内存读取一段张量 | 验证一次四拍 INCR 读、R 通道反压、`RLAST` 和 4 KiB 边界 |
| 7 | [AHB-Lite](ahb-lite/README.md) | CPU 以流水方式访问 NPU 寄存器 | 验证地址期和数据期重叠、CONFIG 两拍等待和两拍 ERROR |
| 8 | [AHB5（AMBA 5）](ahb5/README.md) | CPU 通过带属性的接口访问共享存储和外设 | 计算写掩码，画独占成功与冲突，并核对接口属性 |
| 9 | [经典 AHB（AMBA 2）](ahb/AMBA2-AHB.md) | CPU 和 DMA 竞争共享总线 | 画出授权交接、RETRY 与 SPLIT 的重新仲裁 |

## 当前练习

在现有四外设波形中找到这三个上升沿。能解释上游 `PSEL` 为什么保持为 1，以及 `psel_targets` 为什么从 `0001` 切到 `0010`，就可以进入 AXI4-Lite。 [对照四外设实测波形](apb3/multi-peripheral/README.md#4-对照实测波形)

| 上升沿 | 观察内容 |
| --- | --- |
| 95 ns | A 的 `CONFIG` 写在 Access 完成。 |
| 105 ns | 采到 B 的 `STATUS` 读 Setup，本地地址是 `0x04`。 |
| 115 ns | B 在 Access 返回 `STATUS=1`。 |

## Vivado 实验流程

1. 把 RTL 加入 **Design Sources**，把 TB 加入 **Simulation Sources**。在 **Simulation Settings** 把 **Simulation top module name** 设为当前实验的 TB 模块名。
2. 运行 **Run Behavioral Simulation**。先检查控制台的通过或失败信息，再到 **Scopes** 核对 TB 顶层及其下的 DUT。
3. 用 XSim 波形先找时钟、复位、握手，再检查地址、数据、计数器或状态。若输入整段显示 `Z`，先排查顶层和端口连线。 [AMD Vivado 仿真设置](https://docs.amd.com/r/2026.1-English/ug900-vivado-logic-simulation/Using-Simulation-Settings)
4. 先运行基准，再按验收清单修改。每个实验保留一段能解释的波形、一份自检日志，以及一句对失败原因或传输时机的说明。

学习 APB3 时，先读 [APB 信号入门](apb3/APB-SIGNALS.md)，再从无等待的 `CONTROL` 写入开始。在原版仿真中先比较 45 ns 的 Setup 和 55 ns 的完成沿，再看 135 ns、145 ns 的等待和 155 ns 的写入。读懂基准之后，再把 `CONFIG` 改成一拍等待并同时修改 TB 的预期。第一次进 Vivado 若看到全 `X/Z`，用 [APB3 的顶层检查步骤](apb3/single-peripheral/README.md#用-vivado-xsim-看波形) 排查。

## 模块验收

- [ ] 标出 APB 的跨外设切换、AXI4-Lite 的 AW/W 分离和桥接返回 B 响应的时机。
- [ ] 标出 AXI4-Stream 的包尾停顿、AXI4 四拍读的最后一拍和 AHB-Lite 地址期与数据期重叠的上升沿。
- [ ] 每个带 RTL 的实验保留一份自检日志和一段能解释的 XSim 波形，能够在对应实验中定位一次失败。经典 AHB 和 AHB5 根据对应讲义完成时序及接口属性练习。
- [ ] 能画出 CPU 经桥到寄存器的控制路径，以及内存经 DMA 到计算流水线的数据路径。能解释接口在哪停、哪组数据需要保持。
- [ ] 用 AXI4 与 AXI4-Stream 的停顿波形各指出一处适合放缓冲的位置，写下要保存的数据和控制位。后续把这些场景带到 SRAM 与同步 FIFO 实验。

## 学习记录

| 学习主题 | 自检证据 | 波形或卡点 | 状态 |
| --- | --- | --- | --- |
| APB3 单外设 | [XSim 课程基准](apb3/single-peripheral/results/xsim.log) | 个人自检结果待记录 | 已学习 |
| APB3 四外设 | [A 到 B 的波形](apb3/multi-peripheral/README.md#4-对照实测波形) | 复盘 95–115 ns，标出 A 完成、B 的 Setup 和 B 完成 | 下一项 |
| AXI4-Lite | [XSim 课程基准](axi4-lite/results/xsim.log) | 待记录 | 待开始 |
| AXI4-Lite 转 APB3 桥 | [课程实验说明](apb3/multi-peripheral-with-bridge/README.md#在-vivado-中仿真) | 待记录 | 待开始 |
| AXI4-Stream 与一拍弹性缓冲 | [XSim 课程基准](axi4-stream/results/xsim.log) | 待记录 | 待开始 |
| AXI4 读突发 | [XSim 课程基准](axi4/results/xsim.log) | 待记录 | 待开始 |
| AHB-Lite | [XSim 课程基准](ahb-lite/results/xsim.log) | 待记录 | 待开始 |
| AHB5 | [属性和访问练习](ahb5/README.md#练习) | 待记录 | 待开始 |
| 经典 AHB（AMBA 2） | [仲裁与响应练习](ahb/AMBA2-AHB.md#时序练习) | 待记录 | 待开始 |

[返回学习路线与总进度](README.md)
