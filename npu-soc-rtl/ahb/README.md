# AHB 家族学习路线

AHB 是 AMBA 的一类总线。经典 AMBA 2 AHB 支持共享总线上的多主设备仲裁，AHB-Lite 定义单主设备总线接口，AHB5 在 AHB-Lite 基础上增加按属性声明的能力。现代 Arm AHB 规范 IHI 0033 中的 “AHB” 同时指 AHB-Lite 和 AHB5，经典 AHB 则在 AMBA 2 规范 IHI 0011 中定义。 [AMBA 2 规范](https://documentation-service.arm.com/static/642569a2314e245d086bc87e) · [AHB 规范修订说明](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=17)

## 学习顺序

整个专题排在 AXI4 读突发之后。实操先用 AHB-Lite 建立时序基础，再看 AHB5 扩展，最后读经典 AHB 的共享总线仲裁。协议的历史顺序是经典 AHB、AHB-Lite、AHB5。

| 顺序 | 课题 | 重点 | 练习产出 |
| --- | --- | --- | --- |
| 1 | [AHB-Lite（AMBA 3）](../ahb-lite/README.md) | 复用 NPU 寄存器布局，观察流水、等待和两拍 ERROR。 | 在 Vivado 运行自检，对照实测波形。 |
| 2 | [AHB5（AMBA 5）](../ahb5/README.md) | 保护属性、独占访问、内存类型、写选通和接口奇偶校验。 | 根据接口声明列出信号和配套用例，再检查掩码、冲突和响应。 |
| 3 | [经典 AHB（AMBA 2）](AMBA2-AHB.md) | 主设备仲裁、锁、RETRY 和 SPLIT。 | 画两个主设备交接总线的时序，标出地址与数据各属于谁。 |

[AHB 传输模式速查](TRANSFER-MODES.md)列出了四种 `HTRANS`、八种 `HBURST`、全部 `HSIZE` 编码，以及读写、锁定、独占和等待的关系。遇到 `SINGLE`、`INCR4` 或 `WRAP4` 时，从这里查。经典 AHB 和 AHB5 提供讲义与验收练习，AHB-Lite 提供 RTL、Testbench 和 Vivado 基准。

从 AXI4 接过来看，AHB 的 `HREADY` 推进地址期和数据期，同一上升沿可以结束上一笔数据期并接收下一笔地址期。读现有 AHB-Lite 波形时，先对照总线 `HADDR` 和外设锁存的 `data_addr`。
