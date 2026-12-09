# 经典 AHB（AMBA 2）

经典 AHB 允许多个主设备请求同一条共享总线。系统用仲裁器选出地址期的主设备，用地址译码选出目标外设，再按数据期归属路由写数据和响应。 [Arm AMBA 2 AHB 规范 第 3 章](https://documentation-service.arm.com/static/642569a2314e245d086bc87e#page=36)

## 主设备交接

| 信号 | 来源 | 用法 |
| --- | --- | --- |
| `HBUSREQx` | 主设备 x | 请求使用总线。 |
| `HGRANTx` | 仲裁器 | 表示仲裁选择。主设备在同时采到本路授权和 `HREADY=1` 的上升沿取得地址总线。 |
| `HLOCKx` | 主设备 x | 申请锁定访问序列。 |
| `HMASTER` / `HMASTLOCK` | 仲裁器 | 识别当前地址期的主设备及其锁定状态。 |
| `HSPLITx[15:0]` | 支持 SPLIT 的外设 x | 按主设备编号通知仲裁器，哪一路可以重新参与仲裁并重试。 |

当地址总线交给 DMA 时，CPU 的最后一笔数据期仍可能在执行。互连因此需要区分**当前地址来自哪一个主设备**和**当前写数据属于哪一个主设备**。先用 `HREADY` 找交接沿，再跟踪地址期归属在哪个沿进入数据期。 [Arm AMBA 2 §3.11](https://documentation-service.arm.com/static/642569a2314e245d086bc87e#page=62)

## 四种响应

| `HRESP[1:0]` | 响应 | 主设备和仲裁器的行为 |
| --- | --- | --- |
| `00` | OKAY | `HREADY=0` 时继续等，`HREADY=1` 时成功完成。 |
| `01` | ERROR | 当前访问失败。 |
| `10` | RETRY | 取消已经放出的后续地址，等重新取得总线后重发当前访问。仲裁继续按原优先级执行。 |
| `11` | SPLIT | 同样取消后续地址并等待重发。仲裁器暂时屏蔽该主设备，收到 `HSPLITx` 对应位后再恢复其仲裁资格。 |

`ERROR`、`RETRY`、`SPLIT` 的响应阶段占两拍。第一拍给出响应码并保持 `HREADY=0`，第二拍保持同一响应码并把 `HREADY` 拉高。外设在响应前还可以插入 `HRESP=OKAY` 的等待拍。AHB-Lite 和 AHB5 的普通响应则是 1 位 `HRESP`，编码见各自规范。 [Arm AMBA 2 §3.9–3.10](https://documentation-service.arm.com/static/642569a2314e245d086bc87e#page=55) · [SPLIT 与 RETRY](https://documentation-service.arm.com/static/642569a2314e245d086bc87e#page=58)

## 时序练习

1. 让 CPU 发出最后一笔写，同时 DMA 请求总线。在一次等待拍和一次完成拍上分别标出 `HGRANT`、地址期主设备与数据期主设备。验收点是 DMA 地址的切换没有把 CPU 尚在进行的写数据换掉。
2. 假设 CPU 优先级高于 DMA，两者都持续请求。分别画 CPU 收到 RETRY 和 SPLIT 的轨迹。预期在 RETRY 路径继续按原优先级仲裁，在 SPLIT 路径让 DMA 有机会先运行，CPU 收到解屏蔽通知后再参与仲裁。
3. 把第 1 题改成 CPU 发起锁定序列。标注 DMA 何时可以重新取得总线，以及哪些写数据仍属于锁定序列。

[返回 AHB 家族](README.md) · [下一项 AHB-Lite 仿真](../ahb-lite/README.md)
