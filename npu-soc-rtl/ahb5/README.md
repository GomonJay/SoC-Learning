# AHB5（AMBA 5）

AHB5 沿用 AHB-Lite 的地址期、数据期、等待和 1 位 `HRESP`，再通过接口属性声明扩展能力。IHI 0033 Issue B 引入 AHB5，Issue C 增加写选通、信号宽度属性、User 信号更新、信号有效性规则和奇偶校验。接两个 IP 前，先看双方各自声明支持什么。 [Arm AHB 规范 §1.2](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=17) · [Arm AMBA 5 架构说明](https://www.arm.com/en/architecture/system-architectures/amba/amba-5)

## 属性和信号

| 能力 | 对应属性或信号 | RTL 学习重点 |
| --- | --- | --- |
| 安全访问 | `Secure_Transfers`、`HNONSEC` | `HNONSEC=1` 标记 Non-secure，随地址期传递并在同一突发保持。访问权限由系统的地址与安全策略处理。 |
| 扩展内存类型 | `Extended_Memory_Types`、`HPROT[6:0]` | 阅读 Device 与 Normal 的编码，追踪缓冲、缓存和共享属性在桥和互连中怎么传。 |
| 独占访问 | `Exclusive_Transfers`、`HEXCL`、`HMASTER`、`HEXOKAY` | 读后建立监视。其他主设备写入同一监视位置后，原主设备的独占写失败，按响应决定是否重走读改写。 |
| 写选通 | `Write_Strobes`、`HWSTRB` | 用 `HADDR/HSIZE` 算有效 byte lane，再与数据期的 `HWSTRB` 取交集。 |
| 接口奇偶校验 | `Check_Type`、各信号对应的 `*CHK` | 配置 `Odd_Parity_Byte_All` 时，按规范规定的分组和有效周期检查奇校验。 |
| 端序 | `Endian` | 区分小端与大端 BE8、BE32 的地址到 byte lane 映射，尤其是窄访问。 |
| 时钟沿间的稳定性 | `Stable_Between_Clock` | 该属性为真时，要求本应稳定的信号在两个上升沿之间也保持稳定且无毛刺。 |
| 原子性 | single-copy atomicity、`Multi_Copy_Atomicity` | 前者关注声明的原子粒度内，观察者是否只能看到完整更新。后者关注多个观察者看到写入的顺序及可见性。 |
| 多片选 | 多路 `HSELx` | 单个外设接口可对应多个地址窗口。数据期的响应选择跟随已接收的片选。 |
| 用户信号 | `HAUSER`、`HWUSER`、`HRUSER`、`HBUSER` | 分别随地址、写数据、读数据和响应传递。具体含义由连接双方约定。 |
| 接口宽度和有效性 | `ADDR_WIDTH`、`DATA_WIDTH`、`HPROT_WIDTH`、`HMASTER_WIDTH` 等 | 检查地址、数据和属性宽度，再按地址期、读数据期或写数据期判断每个信号何时必须有效。 |

[Arm AHB 规范 §3.5 写选通](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=34) · [第 8–12 章 信号有效性、原子性、独占、User 和校验](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=73) · [附录 A 接口信号表](https://documentation-service.arm.com/static/6141bf0d674a052ae36ca811#page=98)

## 练习

1. **字节掩码。** 32 位小端接口写同一个字中偏移 2 的半字，`HSIZE=001`，`HWSTRB=0101`，`HWDATA=0xA1B2_C3D4`。先找 `HADDR/HSIZE` 允许的 lane。`1100 & 0101 = 0100`，所以原字 `0x1122_3344` 更新为 `0x11B2_3344`。再加一个全零选通的用例。
2. **独占冲突。** 画一笔主设备 A 的独占读，随后让 B 写同一监视位置，再画 A 的独占写。验收点是 A 观察到独占失败，B 的已提交值保留。另画一条没有冲突的成功路径，对比 `HEXOKAY`。
3. **权限和错误。** 为一个只允许 Secure 访问的窗口写出四组预期，覆盖 Secure/Non-secure 各一组读写。验收点是拒绝写不会更新寄存器，错误响应仍按 AHB 的两拍规则返回。另列一个奇偶校验错误注入用例，按有效数据期检查。

[返回 AHB 家族](../ahb/README.md) · [下一项 经典 AHB](../ahb/AMBA2-AHB.md)
