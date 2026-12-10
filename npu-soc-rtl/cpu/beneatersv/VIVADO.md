# BenEaterSV · SAP-1 CPU 入门实验

这个实验用一段预装程序跑一个 8 位 CPU。CPU 用 4 位地址访问 16 个字节的存储，指令和数据共用这些位置。先跟一条指令从取指到执行，再打开 Vivado 对照波形。 [上游项目说明](README.md)

## 先读这三个文件

1. [cpu_main.sv](rtl/cpu_main.sv) 把 CPU 核和存储连起来。在图纸上标出地址、写数据、读数据和写使能的方向。
2. [cpu_mem.sv](rtl/cpu_mem.sv) 预装了机器码和数据。看开头三条指令，再找地址 14 和 15 的操作数。
3. [cpu_core.sv](rtl/cpu_core.sv) 包含程序计数器 `pc`、存储器地址寄存器 `mar`、指令寄存器 `ir` 和寄存器 `a/b`。先找 `TC0`、`TC1` 两个取指步骤，然后只看 `LDA`、`ADD`、`OUT` 对应的分支。

## 第一段程序怎样跑

| 指令地址 | 机器码 | 指令 | 应该观察到什么 |
| --- | --- | --- | --- |
| `0x0` | `0x1E` | `LDA 14` | 读地址 `0xE`，把 `0xEA` 存进 `a`。 |
| `0x1` | `0x2F` | `ADD 15` | 从地址 `0xF` 把 `0x04` 读到 `b`，然后把 `0xEA + 0x04 = 0xEE` 写回 `a`。 |
| `0x2` | `0xE0` | `OUT` | 把累加器里的 `0xEE` 送到输出。 |

这里每条指令会分成多个时钟步骤。指令高 4 位选择操作，低 4 位在 `LDA` 和 `ADD` 中给出存储地址。看 `ADD` 时先找 `ir=0x2F`，再找 `mar=0xF`、`b=0x04` 和 `a=0xEE` 各自出现的时机。这个例程的存储在下降沿工作，CPU 的寄存器在上升沿更新。对照波形时把两个方向的边沿都显示出来。 [存储 RTL](rtl/cpu_mem.sv) · [CPU RTL](rtl/cpu_core.sv)

## 用 Vivado XSim 运行

- **Design Sources** 加入 `rtl/cpu_core.sv`、`rtl/cpu_main.sv`、`rtl/cpu_mem.sv`。将 `rtl/` 加入仿真包含目录，使编译器能找到 [cpu_package.svh](rtl/cpu_package.svh)。
- **Simulation Sources** 加入 [isim/cpu_tb.sv](isim/cpu_tb.sv)，仿真顶层设为 **`cpu_tb`**。运行 **Run Behavioral Simulation → Run All**。验证基准使用 Vivado 2026.1。
- 如果使用命令行，在本实验目录执行下列命令。命令应在已配置 Vivado 工具的终端中输入。

```powershell
New-Item -ItemType Directory -Path logs -Force | Out-Null
xvlog -sv -i rtl rtl/cpu_core.sv rtl/cpu_main.sv rtl/cpu_mem.sv isim/cpu_tb.sv
xelab -debug typical -s sap1 work.cpu_tb
xsim sap1 -runall
```

控制台第一次出现 `OUT: 0xee (238)`，后续计数程序会溢出到 `OUT: 0x00 (0)`，最后出现 `HLT`。仿真波形从 **Scopes → cpu_tb → main → core** 加入 `clk`、`t_cyc`、`pc`、`mar`、`ir`、`a`、`b` 和输出使能 `o_rdy`。用已有仿真快照查看波形时，可运行 `xsim sap1 -gui`。

- [ ] 能顺着波形说明 `PC` 怎样定位一条指令，`IR` 怎样保存机器码。
- [ ] 能找出 `ADD` 从存储器读操作数、在寄存器 `a` 中得到 `0xEE` 的时钟沿。

## 上游与 Vivado 兼容性

本目录导入自 **XarkLabs/BenEaterSV** 的提交 `a23221426c3a`。导入版在 `cpu_core.sv` 里为微指令步数加了显式转换 `tcyc_t'(t_cyc + 1'b1)`，以满足 Vivado 对枚举类型赋值的检查。 [上游提交](https://github.com/XarkLabs/BenEaterSV/commit/a23221426c3aa7f27cda17c964f1769b8ee9cd1d) · [MIT 许可证与版权声明](LICENSE)
