# AHB 传输模式速查

`HTRANS` 描述这一拍在传输序列里的角色，`HBURST` 描述突发的拍数和地址走法，`HSIZE` 描述每拍的访问大小，`HWRITE` 描述读写方向。它们从地址期一起进入外设。数据期的等待由 `HREADYOUT/HREADY` 控制。 [Arm AHB 规范 第 3 章](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=27)

## HTRANS 的四种类型

| `HTRANS[1:0]` | 类型 | 当前地址期 |
| --- | --- | --- |
| `00` | IDLE | 总线没有要发起的传输。 |
| `01` | BUSY | 主设备在突发的拍之间插入空档。地址和控制指向下一拍，BUSY 本身不计为数据拍。 |
| `10` | NONSEQ | 发起一笔单拍访问，或者开始一次新突发的首拍。 |
| `11` | SEQ | 突发的后续拍，地址按该突发的递增或回绕规则前进。 |

`IDLE` 和 `BUSY` 自身对应零等待的 OKAY 响应，当前看到的 `HREADY=0` 仍可能来自上一笔数据期。区分内部插空的 BUSY 和从设备延长数据期的等待。 [Arm AHB 规范 §3.2、§3.7](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=30)

## HBURST 的八种编码

| `HBURST[2:0]` | 类型 | 拍数 | 地址变化 |
| --- | --- | --- | --- |
| `000` | SINGLE | 1 | 只传一拍。 |
| `001` | INCR | 未预先指定 | 每拍按 `HSIZE` 递增。 |
| `010` | WRAP4 | 4 | 到 4 拍窗口末尾后回到窗口起点。 |
| `011` | INCR4 | 4 | 每拍递增。 |
| `100` | WRAP8 | 8 | 到 8 拍窗口末尾后回到窗口起点。 |
| `101` | INCR8 | 8 | 每拍递增。 |
| `110` | WRAP16 | 16 | 到 16 拍窗口末尾后回到窗口起点。 |
| `111` | INCR16 | 16 | 每拍递增。 |

例如 `WRAP4`、每拍 4 字节、起始地址 `0x34`，回绕窗口是 `0x30–0x3F`，地址依次为 `0x34 → 0x38 → 0x3C → 0x30`。同样条件下，`INCR4` 的末拍地址是 `0x40`。AHB 的递增突发不能跨过 **1 KiB** 地址边界。 [Arm AHB 规范 §3.6](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=35)

## HSIZE、读写与访问属性

| `HSIZE[2:0]` | `000` | `001` | `010` | `011` | `100` | `101` | `110` | `111` |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 每拍字节数 | 1 | 2 | 4 | 8 | 16 | 32 | 64 | 128 |

有效访问按每拍大小对齐，大小也必须适合数据总线宽度。例如在 32 位接口中，4 字节写的地址需要按 4 字节对齐。1 字节或 2 字节访问使用地址偏移对应的 byte lane。 `HWRITE=0` 读 `HRDATA`，`HWRITE=1` 写 `HWDATA`。在支持写选通的 AHB 接口上，`HWSTRB` 可以进一步从本拍有效 byte lane 中选出要写的字节。 [Arm AHB 规范 §3.4–3.5、§6.1](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=33)

| 访问或响应 | 观察信号 | 实际含义 |
| --- | --- | --- |
| 普通读写 | `HWRITE`、`HREADY`、`HRESP` | 按完成沿提交或采样本笔数据。 |
| 锁定序列 | `HMASTLOCK` | 通知互连或相关外设，当前访问属于同一个锁定序列。 |
| 独占序列 | `HEXCL`、`HMASTER`、`HEXOKAY` | AHB5 可选能力。独占写的结果取决于监视状态。 |
| 普通等待 | `HREADY=0` 和 OKAY | 数据期延长，后续地址期也暂未推进。 |
| ERROR | `HRESP` 置为 ERROR，`HREADY` 先低后高 | 先给主设备一个周期处理后续地址，再结束当前错误访问。 |
| RETRY / SPLIT | 经典 AHB 的 2 位 `HRESP` | 当前访问需要重发，两种响应的仲裁行为见[经典 AHB](AMBA2-AHB.md)。 |

[锁定规则 §3.3](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=32) · [独占访问 第 10 章](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=81) · [ERROR 响应 §5.1.3](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=61)

## 练习

- 画一个 `NONSEQ → SEQ → BUSY → SEQ → SEQ` 的 `WRAP4` 地址序列。在一个有效拍的数据期插入一拍等待，再标记四个有效地址沿和数据完成沿。BUSY 和等待都不消耗数据拍。
- 判断 `0x3FC` 开始的四拍字访问能否作为一个 `INCR4`。参考结果是不能，第二拍已经到了 `0x400`。应在边界两侧分别发起访问。
- 在[现有 AHB-Lite 寄存器实验](../ahb-lite/README.md)里看 TB 如何验证 `HBURST=INCR4` 被拒绝。该 RTL 只支持对齐的 32 位 `SINGLE`，这项检查验证的是该寄存器块的接口约定。

[返回 AHB 家族](README.md)
