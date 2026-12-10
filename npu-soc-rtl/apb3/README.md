# APB3 学习总览

先读 [APB 信号入门](APB-SIGNALS.md)，弄清楚信号方向、Setup、Access、等待周期和完成沿。先看单外设，再跑四外设波形。学完 AXI4-Lite 后再回来看桥接。 [AXI4-Lite 实验](../axi4-lite/README.md)

| 实验 | 学习重点 | 仿真顶层 |
| --- | --- | --- |
| [单外设](single-peripheral/README.md) | 读写 CONTROL、STATUS、CONFIG，观察等待周期和错误响应 | `tb_apb_npu_regs` |
| [四外设](multi-peripheral/README.md) | 地址译码、独立片选、响应选择和跨外设连续访问 | `tb_apb_four_peripherals` |
| [四外设桥接](multi-peripheral-with-bridge/README.md) | 对照 AXI4-Lite 握手、APB 等待和响应返回 | `tb_axi_lite_apb_four_peripherals` |

```text
apb3/
├── APB-SIGNALS.md        信号与协议理论
├── rtl/
│   └── apb_npu_regs.sv   各实验共用的寄存器块
├── single-peripheral/    单外设讲义、Testbench、仿真和波形
├── multi-peripheral/     四外设的译码、封装、Testbench、仿真和波形
└── multi-peripheral-with-bridge/  AXI4-Lite 转 APB3 桥接与四外设联调
```

下载或克隆时保留整个 `apb3` 目录。每个实验都有自己的 README 和运行步骤，编译时从 [rtl](rtl/) 取共用寄存器块。

## 单外设之后

在 95–115 ns 的波形上找出 A 的 `CONFIG` 写完成沿和 B 的 `STATUS` 读。说明为什么上游 `PSEL` 可以一直为 1，以及返回数据、就绪和错误来自哪一路。 [四外设实测波形](multi-peripheral/README.md#4-对照实测波形)

### APB4 和 APB5 什么时候学

先学 APB3 的基本传输。看波形时，先能指出哪一拍是 Setup、哪几拍在等待、哪个上升沿完成传输。APB4 和 APB5 的扩展功能按下面的顺序补。

- **APB4 的 `PSTRB` 优先补。** 32 位总线上，`PSTRB=4'b0001` 只写最低字节。先记住按字节写入的概念，学习 AXI4-Lite 的 `WSTRB` 时会动手验证。
- **APB4 的 `PPROT` 遇到权限需求时再学。** 它携带访问保护属性。涉及安全域、特权访问或互连权限检查时，再结合接口规格深入。
- **APB5 等项目需要时再学。** 对接带低功耗唤醒、用户自定义属性或接口奇偶校验的 IP 时，再查相应信号和时序。

## 用 Vivado XSim 看波形

在 Vivado 的 **Simulation Settings** 中设好上表对应的 Testbench 顶层，再运行 **Behavioral Simulation**。如果输入全是 `Z`、输出全是 `X`，先看 [单外设讲义的顶层排查](single-peripheral/README.md#用-vivado-xsim-看波形)。

[返回 AMBA 学习计划](../AMBA.md)
