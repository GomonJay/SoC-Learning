# APB 信号入门｜先读协议，再看 RTL

APB（Advanced Peripheral Bus）常用来让 CPU 读写片上外设的控制和状态寄存器。实验场景是 CPU 经 APB 桥写 NPU 的 `CONTROL` 和 `CONFIG`，或读回 `STATUS`。仿真用 Testbench 扮演 APB 请求方，用 `apb_npu_regs` 扮演响应方。读完这一页时，你应当能解释每个端口、指出一次访问的完成沿，并说出有等待时哪些信号要保持。

```text
                         PSELx, PENABLE, PADDR, PWRITE, PWDATA
请求方（桥 / Testbench） ──────────────────────────────────> 响应方（NPU 寄存器）
                         PREADY, PRDATA, PSLVERR
                        <──────────────────────────────────
时钟与复位                  PCLK, PRESETn ──> 两端
```

## APB3 的 10 个信号

下表写的是本实验的端口宽度。APB 允许最多 32 位地址，读写数据总线宽度为 8、16 或 32 位。规范把请求方称为 **Requester**，把响应方称为 **Completer**。在单外设 RTL 中，`PSELx` 就是端口 `psel`。 [Arm IHI 0024E，第 2 章和附录 A](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=16)

| 信号 | 谁驱动 | 本例宽度 | 含义与观察时机 |
| --- | --- | --- | --- |
| `PCLK` | 时钟源 | 1 位 | 总线时钟。在上升沿判断每笔传输是否完成。本例周期为 10 ns，TB 在下降沿改变请求，留出半拍给 RTL 响应。 |
| `PRESETn` | 复位源 | 1 位 | 低有效复位，`0` 表示复位，`1` 表示释放。本例复位会把 `enable_o`、`start_o`、`config_o` 和等待计数清零。 |
| `PSELx` | 请求方 | 每外设 1 位 | 选中第 `x` 个外设。该外设的 Setup 和 Access 期间保持为 `1`。紧接着访问同一个外设时它可以持续为 `1`。 |
| `PENABLE` | 请求方 | 1 位 | 标记传输阶段。选中时，`0` 是 Setup，`1` 是 Access。Access 遇到等待时持续为 `1`。下一笔访问重新经历一拍 Setup。 |
| `PADDR` | 请求方 | 32 位 | 本次访问的**字节地址**。从 Setup 给出，保持到完成沿。本实验用本地偏移，`0x00` 是 CONTROL，`0x04` 是 STATUS，`0x08` 是 CONFIG。 |
| `PWRITE` | 请求方 | 1 位 | `1` 表示写，`0` 表示读。从 Setup 到完成沿保持方向。 |
| `PWDATA` | 请求方 | 32 位 | 写入的值。写传输从 Setup 给出，等待期间保持，外设在完成沿接收。读传输忽略这组数据。 |
| `PREADY` | 响应方 | 1 位 | 在选中的 Access 中，`0` 插入一个等待周期，`1` 允许在当前上升沿完成。只在 `PSELx=PENABLE=1` 时用它判断完成。 |
| `PRDATA` | 响应方 | 32 位 | 外设返回的读数据。成功读传输在完成沿采样，等待期间可以变化。写传输使用独立的 `PWDATA`。 |
| `PSLVERR` | 响应方 | 1 位 | 完成沿上的错误响应，`1` 表示这笔访问以错误结束，`0` 表示成功。错误读的数据值可能无效。错误写是否改变外设状态由外设定义，本例约定非法写没有副作用。 |

始终能在第一拍 Access 完成的外设可以把 `PREADY` 恒置为 `1`。省略错误响应的外设等效于给请求方提供 `PSLVERR=0`。共享 APB 上，某外设可能在自身 `PSELx=0` 时看到公共 `PENABLE=1`，因此它先看自己的片选。NPU 的 `busy_i`、`enable_o`、`start_o`、`config_o` 接到寄存器块的另一侧，承担业务状态和控制。 [Arm IHI 0024E，第 3 章和附录 B](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=20)

## 一次传输怎样完成

下面的判断都以 **PCLK 上升沿采到的值**为准。波形里寄存器常在同一时间戳显示更新后的值，判断握手时先看上升沿到来前已稳定的信号。

| `PSELx` | `PENABLE` | `PREADY` | 该上升沿的含义 |
| --- | --- | --- | --- |
| 0 | 任意 | 任意 | 当前外设未被选中。 |
| 1 | 0 | 任意 | **Setup**。地址和方向已给出，写请求还给出数据。Setup 固定一拍，下一拍进入 Access。 |
| 1 | 1 | 0 | **Access 等待**。保持片选、阶段、地址、方向，写时还要保持写数据。 |
| 1 | 1 | 1 | **Access 完成**。请求方此时看 `PSLVERR`，成功读时取 `PRDATA`。 |

因此，一笔传输最少占 **两拍**，即一拍 Setup 和一拍 Access。两个等待周期会把总长度延长到四拍。请求方准备下一笔时，紧接着开始新的 Setup 或回到空闲。 [Arm IHI 0024E，第 4 章](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=34)

## 先读这一笔写，再读有等待的读

### CONTROL 无等待写入和读回

先看图中的三个控制信号，再看下面的数据。表中的 `PREADY=0` 是本实验在 Setup 的实现取值。

![CONTROL 的无等待写和背靠背读](single-peripheral/waves/control-timing.svg)

| 上升沿 | `PSEL/PENABLE/PREADY` | `PADDR` 和方向 | 结果 |
| --- | --- | --- | --- |
| 45 ns | `1 / 0 / 0` | `0x00`，写 | 写请求已摆好，`PWDATA=0x00000003`。 |
| 55 ns | `1 / 1 / 1` | `0x00`，写 | 写完成。bit 0 使能，bit 1 在完成沿后触发一拍 `start_o`。 |
| 65 ns | `1 / 0 / 0` | `0x00`，读 | 同一外设仍被选中，`PENABLE` 的低电平标出了下一笔 Setup。 |
| 75 ns | `1 / 1 / 1` | `0x00`，读 | 读完成，采样到 `PRDATA=0x00000001`。启动位读回为 0。 |

### CONFIG 两拍等待后读回

在 [CONFIG 时序图](single-peripheral/waves/config-timing.svg) 找 **165 ns**。这是对 `0x08` 的读 Setup。**175 ns** 与 **185 ns** 都是 `PSEL=1`、`PENABLE=1`、`PREADY=0`，因此请求方维持 `PADDR=0x08` 和 `PWRITE=0`。185 ns 沿后计数归零，`PREADY` 升高。**195 ns** 才采样 `PRDATA=0x12345678`。这笔读从 Setup 到完成，经历一拍 Setup、两拍等待和一拍完成。

再用 [XSim 日志](single-peripheral/results/xsim.log) 找 **215 ns** 的 STATUS 写入。此时 `PREADY=1`、`PSLVERR=1`，这是**已完成的错误访问**。比较 175 ns 的等待和 215 ns 的错误，就能区分这两个返回信号。

## APB4、APB5 增加的信号

先掌握上面的十个信号。下面这些名称用于阅读其他 APB 端口表，是否出现取决于版本和接口属性。 [Arm IHI 0024E，附录 B 表 B-1 与 B-2](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=44)

| 版本 | 信号 | 谁驱动 | 用途 |
| --- | --- | --- | --- |
| APB4 起 | `PSTRB` | 请求方 | 写字节使能，每 8 位数据对应 1 位。32 位宽时，`4'b0010` 只写 `PWDATA[15:8]`。读传输时全为 0。 |
| APB4 起 | `PPROT[2:0]` | 请求方 | 访问属性。位 0 区分普通/特权，位 1 区分 Secure/Non-secure，位 2 提示数据/指令。每组第二个属性以 1 表示。 |
| APB5 | `PWAKEUP` | 请求方 | 唤醒提示，可通知时钟或电源控制逻辑接口有活动。 |
| APB5 | `PNSE` | 请求方 | 支持 RME 时，与 `PPROT[1]` 组合表示物理地址空间。 |
| APB5 | `PAUSER` | 请求方 | 用户自定义的请求属性，读写请求都可以携带。 |
| APB5 | `PWUSER` | 请求方 | 随写数据发送的用户属性。 |
| APB5 | `PRUSER` | 响应方 | 读数据的用户属性，在读完成沿观察。 |
| APB5 | `PBUSER` | 响应方 | 用户自定义的响应属性，在读或写完成时返回。 |

支持接口奇校验的 APB5 还能携带校验信号。请求方有 `PADDRCHK`、`PCTRLCHK`（覆盖 `PWRITE/PPROT/PNSE`）、`PSELxCHK`、`PENABLECHK`、`PWDATACHK`、`PSTRBCHK`、`PWAKEUPCHK`、`PAUSERCHK`、`PWUSERCHK`。响应方有 `PREADYCHK`、`PRDATACHK`、`PSLVERRCHK`、`PRUSERCHK`、`PBUSERCHK`。各校验信号的位宽和有效条件见规范表 5-1。 [Arm IHI 0024E，表 5-1](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=40)

## 自测

1. 上升沿采到 `PSEL=1`、`PENABLE=0`、`PREADY=1`，地址和数据都正确。寄存器现在可以写入吗？
2. 写入时连续两个上升沿采到 `PSEL=PENABLE=1`、`PREADY=0`。请求方需要保持哪五个信号？
3. 上升沿采到 `PSEL=PENABLE=PREADY=1`、`PSLVERR=1`。请求方应继续等待，还是可以结束本次访问？

<details>
<summary>展开答案</summary>

1. 还在 Setup。下一拍进入 Access，等到 `PSEL/PENABLE/PREADY` 全为 1 的上升沿才完成。
2. `PSEL`、`PENABLE`、`PADDR`、`PWRITE`、`PWDATA`。
3. 结束访问，并处理错误响应。

</details>

[继续单外设实验](single-peripheral/README.md) · [查看 AMBA 学习计划](../MONTH01.md)
