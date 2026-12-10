# 仓库目录导航

从 [NPU / SoC RTL 学习路线](npu-soc-rtl/README.md) 找当前主题，再到 [AMBA 学习计划](npu-soc-rtl/AMBA.md) 看各实验的目标和验收项。选定实验后，打开它自己的 README，里面有 Vivado 操作步骤和仿真顶层。

## 完整目录树

```text
SoC-Learning/
└── npu-soc-rtl/                   NPU / SoC RTL 学习资料与实验
    ├── apb3/                      APB 信号理论、单外设、四外设和桥接实验
    │   ├── rtl/                   各 APB 实验共用的寄存器块
    │   ├── single-peripheral/     单外设讲义与 Testbench
    │   │   ├── results/
    │   │   ├── vivado/
    │   │   └── waves/
    │   ├── multi-peripheral/      四外设的地址译码、封装与 Testbench
    │   │   ├── results/
    │   │   ├── vivado/
    │   │   └── waves/
    │   └── multi-peripheral-with-bridge/  AXI4-Lite 转 APB3 与四外设联调
    ├── axi4-lite/                 NPU 控制寄存器的 AXI4-Lite 接口
    │   ├── results/
    │   ├── vivado/
    │   └── waves/
    ├── axi4-stream/               AXI4-Stream 单拍弹性缓冲
    │   ├── results/
    │   ├── vivado/
    │   └── waves/
    ├── axi4/                      面向 DMA 场景的 AXI4 读突发
    │   ├── results/
    │   ├── vivado/
    │   └── waves/
    ├── ahb/                       AHB 家族、经典 AHB 和传输模式速查
    ├── ahb-lite/                  AHB-Lite 寄存器外设和 Vivado 自检
    │   ├── results/
    │   ├── vivado/
    │   └── waves/
    ├── ahb5/                      AHB5 接口属性和访问练习
    └── cpu/                       CPU 入门实验
        └── beneatersv/            SAP-1 CPU、Vivado 讲义与上游许可
            ├── rtl/               CPU 核、存储和顶层
            ├── isim/              SystemVerilog Testbench
            ├── vsim/              Verilator 仿真
            ├── icebreaker/        iCEBreaker 板级工程
            ├── upduino/           UPduino 板级工程
            └── pics/              上游波形与板卡图片
```

## 各实验目录怎么用

| 目录入口 | 读代码时关注什么 | Vivado 仿真顶层 |
| --- | --- | --- |
| [BenEaterSV](npu-soc-rtl/cpu/beneatersv/VIVADO.md) | 看 `PC`、`IR` 和累加器怎样随指令推进。 | `cpu_tb` |
| [APB3 单外设](npu-soc-rtl/apb3/single-peripheral/README.md) | 从 Setup 追到 Access 完成沿，观察寄存器写入、等待和错误响应。 | `tb_apb_npu_regs` |
| [APB3 四外设](npu-soc-rtl/apb3/multi-peripheral/README.md) | 从全局地址找到本地偏移和独立片选，再追踪选中外设的读数据、就绪和错误响应。 | `tb_apb_four_peripherals` |
| [AXI4-Lite](npu-soc-rtl/axi4-lite/README.md) | 看 AW 与 W 分开到达、字节写掩码，以及 B/R 响应在反压下如何保持。 | `tb_axi4lite_npu_regs` |
| [AXI4-Lite 转 APB3 桥](npu-soc-rtl/apb3/multi-peripheral-with-bridge/README.md) | 对照 AW/W/B 握手、APB 等待与选中外设的响应。 | `tb_axi_lite_apb_four_peripherals` |
| [AXI4-Stream](npu-soc-rtl/axi4-stream/README.md) | 看缓冲如何在反压下保持数据、`TKEEP` 和 `TLAST`。 | `tb_axis_elastic_buffer` |
| [AXI4](npu-soc-rtl/axi4/README.md) | 看读突发的地址、拍计数、`RLAST` 和 4 KiB 边界。 | `tb_axi4_read_burst` |
| [AHB-Lite](npu-soc-rtl/ahb-lite/README.md) | 对照地址期、数据期、HREADY 等待和两拍 ERROR。 | `tb_ahb_lite_npu_regs` |
| [AHB5](npu-soc-rtl/ahb5/README.md) | 查阅可选接口属性，练习独占访问和写字节掩码。 | — |
| [经典 AHB](npu-soc-rtl/ahb/AMBA2-AHB.md) | 看共享总线的主设备归属和 RETRY/SPLIT。 | — |

APB 的单外设、四外设和桥接实验共同引用 [`apb3/rtl/apb_npu_regs.sv`](npu-soc-rtl/apb3/rtl/apb_npu_regs.sv)。运行任一 APB 实验时，保留整个 `apb3/` 目录。读信号定义可以直接打开 [APB 信号入门](npu-soc-rtl/apb3/APB-SIGNALS.md)。AHB 的入口包含家族说明和传输模式速查。 [AHB 家族](npu-soc-rtl/ahb/README.md)

## 实验里的三个配套子目录

| 子目录 | 内容 | 什么时候打开 |
| --- | --- | --- |
| `results/` | 已验证的 XSim 或 Icarus Verilog 基准日志。 | 跑完自检后，对照自己的输出和 `PASS` 结果。 |
| `vivado/` | `run.tcl` 是 XSim 批处理脚本，`.wcfg` 保存波形中的信号、顺序和显示格式。 | 用命令行运行 XSim 或恢复波形布局时。Vivado 的 `.wdb` 波形数据库由仿真生成。 |
| `waves/` | 仿真导出的 `.vcd`，以及示例时序图的 `.svg` 和 WaveJSON `.json`。 | 读讲义时看 SVG；想逐沿查看真实信号时打开 VCD；编辑图时用 WaveJSON。 |

从源码开始时，将实验 README 列出的 RTL 加入 **Design Sources**，将 `tb_*.sv` 加入 **Simulation Sources**，再选择上表中的仿真顶层。
