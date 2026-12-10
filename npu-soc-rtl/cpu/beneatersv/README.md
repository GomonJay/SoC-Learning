# BenEaterSV · 用 SystemVerilog 实现的 SAP-1 计算机

作者 Xark。项目使用 MIT 许可证。 [上游仓库](https://github.com/XarkLabs/BenEaterSV) · [英文原文](https://github.com/XarkLabs/BenEaterSV/blob/a23221426c3aa7f27cda17c964f1769b8ee9cd1d/README.md) · [许可证](LICENSE)

如果你用 Vivado，先按中文讲义跑通 `LDA → ADD → OUT`。 [Vivado 仿真与读码步骤](VIVADO.md)

## 项目简介

这是一个用 SystemVerilog 实现的简单 8 位计算机，设计灵感来自 Ben Eater 的 8 位计算机。许多读者已经通过 Ben 的视频了解了这台计算机的工作原理，因此作者把它实现为一个 SystemVerilog FPGA 示例。项目沿用了 Ben 的术语和总体设计，并做了几处调整。 [Ben Eater 的原始项目](https://eater.net/8bit)

- 增加 `ID`（Instruction Done，指令完成）信号，让每条指令在自己的微操作结束后立刻进入下一条，省去多余的周期。
- 用 FPGA 逻辑实现微代码。这部分写法与 Ben 用 Arduino 生成微代码 ROM 的代码思路相似。
- 让 FPGA 块 RAM 在时钟下降沿工作，模拟原设计的异步存储行为，使下一个 CPU 上升沿能取得数据。
- 输出以二进制或十六进制显示。作者把十进制七段数码管译码留作一个可扩展的练习。
- 只要寄存器 `A` 的值为零，零标志就置位。直接装载零也会反映到标志位上。
- `JC` 和 `JZ` 用少量额外逻辑和控制线实现，省去了把微代码 ROM 扩成四倍的开销。FPGA 上的这类 ROM 通常由 LUT 实现。

## CPU 如何运行

**SAP-1** 是 *Simple As Possible* 的缩写，可以理解为「尽可能简单」。这个教学 CPU 有 8 位 ALU 和 4 位地址总线，程序和数据共用 16 个字节的存储。微代码按顺序拉高内部控制信号，决定各寄存器在每个周期从哪里取数据，也决定每条指令怎样执行。

每条指令分成多个时钟步骤，叫做 **T 状态**或 **T 周期**。任何指令的前两步都相同。

1. 把程序计数器 `PC` 的值送到存储器地址寄存器 `MAR`。
2. 从 `MEM[MAR]` 读取下一条指令，把它放进指令寄存器 `IR`，同时递增 `PC`。

后续周期按操作码执行对应步骤，最快的指令共用三个周期。

## 指令表

| 编码 | 指令 | 执行行为 | 周期数 |
| --- | --- | --- | --- |
| `0000 xxxx` | `NOP` | 空操作 | 3 |
| `0001 mmmm` | `LDA M` | 读取 `MEM[M]` 到累加器 `A` | 4 |
| `0010 mmmm` | `ADD M` | `A = A + MEM[M]`，更新进位标志 | 5 |
| `0011 mmmm` | `SUB M` | `A = A - MEM[M]`，更新进位标志 | 5 |
| `0100 mmmm` | `STA M` | 把 `A` 写入 `MEM[M]` | 4 |
| `0101 nnnn` | `LDI N` | 将指令低 4 位给出的立即数 `N` 装入 `A` | 3 |
| `0110 mmmm` | `JMP M` | 跳转到地址 `M`，即 `PC = M` | 3 |
| `0111 mmmm` | `JC M` | 进位标志有效时跳转到地址 `M` | 3 |
| `1000 mmmm` | `JZ M` | 零标志有效时跳转到地址 `M` | 3 |
| `1001 xxxx` | 未用 | 行为与 `NOP` 相同 | — |
| `1010 xxxx` | 未用 | 行为与 `NOP` 相同 | — |
| `1011 xxxx` | 未用 | 行为与 `NOP` 相同 | — |
| `1100 xxxx` | 未用 | 行为与 `NOP` 相同 | — |
| `1101 xxxx` | 未用 | 行为与 `NOP` 相同 | — |
| `1110 xxxx` | `OUT` | 输出累加器 `A` 的值 | 3 |
| `1111 xxxx` | `HLT` | 停止 CPU 执行 | 3 |

`mmmm` 是 4 位存储地址，`nnnn` 是 4 位立即数，`xxxx` 表示该指令不使用这四位。

## 仿真

上游使用 Icarus Verilog 和 Verilator 仿真，有仿真器就可以运行。在配置好上游工具后，用 `make isim` 构建 Icarus 仿真，再用 `make irun` 执行。 [上游 Makefile](Makefile)

![Icarus Verilog 仿真输出](./pics/iverilog_sim_output.png)

预装程序用于演示计数。你可以在 [cpu_mem.sv](rtl/cpu_mem.sv) 的 16 个存储位置中换上别的程序。有些更复杂的示例需要先用表中的未用操作码实现新指令。 [Ben Eater 8 位计算机的程序示例](https://theshamblog.com/programs-and-more-commands-for-the-ben-eater-8-bit-breadboard-computer/)

## FPGA 开发板

上游支持 UPduino V3.x 和 iCEBreaker。两种开发板都使用 Lattice iCE40 UltraPlus 5K FPGA，可用开源工具在 Linux、macOS 或 Windows 上构建。 [UPduino V3.x](https://github.com/tinyvision-ai-inc/UPduino-v3.0) · [iCEBreaker FPGA](https://github.com/icebreaker-fpga/icebreaker) · [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build/releases/latest)

**UPduino** 将 `OUT` 指令的 8 位数据输出到 8 个 GPIO。最低位接 `gpio_2`，最高位接 `gpio_44`。 [完整引脚映射](upduino/cpusys_upd.sv#L79)

![UPduino FPGA 开发板](./pics/UPduino_FPGA.jpg)

**iCEBreaker** 在 PMOD 1A 上用两位七段数码管显示十六进制值，还会在 PMOD 1B 上输出 8 位二进制数据。

![iCEBreaker FPGA 开发板](./pics/iCEBreaker_FPGA.jpg)

两种板卡执行 `HLT` 后都会点亮红色 LED。使用慢时钟时，另一个 LED 会随 T 周期闪烁。

—— [Xark](https://hackaday.io/Xark)
