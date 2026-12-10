# APB3 信号与时序｜跟着 NPU 寄存器例程学

把这个例程想成软件通过总线操作三个寄存器。软件给出**地址、读写方向和写数据**，寄存器块返回**是否完成、读数据和错误**。仿真里，`tb_apb_npu_regs` 扮演请求方，`apb_npu_regs` 是被测的 APB3 外设。先读第 1～5 节，弄清一笔访问如何完成，再看第 6 节的 Vivado 练习。

## 1. 先认清哪些信号是谁驱动的

```text
                       PSEL、PENABLE、PADDR、PWRITE、PWDATA
TB / APB 请求方  ───────────────────────────────────────────▶  apb_npu_regs
                 ◀───────────────────────────────────────────
                               PREADY、PRDATA、PSLVERR

时钟与复位源  ───── PCLK、PRESETn ─────▶  两端
```

规范把两端称为 **Requester（请求方）** 和 **Completer（响应方）**。下表的位宽是本例实际使用的宽度。多外设时，每个外设有自己的 `PSELx`。本文的 `PSEL` 指当前讨论的那一路，RTL 里写作小写 `psel)。 [Arm APB 规范 第 2 章](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=16)

| 信号 | 来源与宽度 | 放到本例里怎么读 |
| --- | --- | --- |
| `PCLK` | 时钟源，1 位 | 总线在上升沿采样。仿真周期为 10 ns，TB 通常在下降沿改请求，让请求在下一个上升沿前稳定。 |
| `PRESETn` | 复位源，1 位 | 低有效。`0` 表示复位。本例用异步复位清除 `enable_o`、`start_o`、`config_o` 和等待计数。 |
| `PSEL` | 请求方，每个外设 1 位 | 这一笔找哪一个外设。从 Setup 到 Access 完成，它都保持为 1。 |
| `PENABLE` | 请求方，1 位 | 选中外设后，用 0 表示 Setup、用 1 表示 Access。Access 等待时继续保持 1。 |
| `PADDR` | 请求方，本例 32 位 | **字节地址**。这里是外设内部偏移，例如 `0x08` 指向 CONFIG。从 Setup 一直保持到完成沿。 |
| `PWRITE` | 请求方，1 位 | `1` 写，`0` 读。它与地址一起说明这次要执行什么操作。 |
| `PWDATA` | 请求方，本例 32 位 | 写的内容。在写 Setup 就给出，有等待时也保持，到写完成沿才由外设使用。 |
| `PREADY` | 响应方，1 位 | 选中的 Access 中，`0` 表示再等一拍，`1` 表示接下来这个采样沿可以完成。 |
| `PRDATA` | 响应方，本例 32 位 | 读回的值。外设在读完成前把数据摆到线上，读方在成功完成的上升沿采样。 |
| `PSLVERR` | 响应方，1 位 | 完成周期的错误标志。`0` 是成功，`1` 是错误。本例在其他阶段把它驱动为 0。 |

`busy_i`、`enable_o`、`start_o`、`config_o` 属于 **NPU 一侧**。APB 读写通过寄存器映射连接到它们。例程假定 `busy_i` 与寄存器块处在同一时钟域。

## 2. 读波形时先看三根线

对每个 **PCLK 上升沿**，先问 `PSEL`、`PENABLE`、`PREADY` 在沿到来前各是多少。所有表格都以沿前稳定、在沿上采到的值为准。标成「沿后」的是寄存器或组合逻辑随后更新的值。

| 在上升沿采到的 `PSEL / PENABLE / PREADY` | 此时发生什么 |
| --- | --- |
| `0 / 任意 / 任意` | 当前外设未被选中。共享总线上其他外设可能正在 Access。 |
| `1 / 0 / 任意` | **Setup**。请求方已经摆好地址、方向和写数据。Setup 占一拍，随后请求方进入 Access。 |
| `1 / 1 / 0` | **Access 等待**。请求方保持片选、阶段、地址和方向。写访问还要保持 `PWDATA`。 |
| `1 / 1 / 1` | **Access 完成**。此时看 `PSLVERR`，成功读时在这个沿采样 `PRDATA`。 |

一笔无等待访问要一拍 Setup 和一拍 Access。有两拍等待时，Access 延长为三拍，整笔共四拍。Setup 里 `PREADY` 可以是 0 或 1，所以判断完成时需要三根信号同时满足。本例在 Setup 令 `PREADY=0`。 [Arm APB 规范 §3.1、§3.3](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=20)

RTL 先把这几个条件变成组合信号。真正提交写入的是后面的 `always_ff`，它会在上升沿检查 `transfer_done && pwrite && !pslverr`。

```systemverilog
assign setup_phase   = psel && !penable;
assign access_phase  = psel && penable;
assign transfer_done = access_phase && pready;
```

[对照 apb_npu_regs 的阶段和握手](rtl/apb_npu_regs.sv#L31-L43) · [对照寄存器写入](rtl/apb_npu_regs.sv#L65-L82)

## 3. 第一笔跟着看 CONTROL 写入与读回

| 本地字节偏移 | 寄存器 | 本例行为 |
| --- | --- | --- |
| `0x00` | CONTROL | 写 bit 0 保存使能，写 bit 1 为 1 产生一拍启动脉冲。读回只包含使能位。 |
| `0x04` | STATUS | 读 bit 0 得到 `busy_i`，其他位读回 0。写入报错。 |
| `0x08` | CONFIG | 保存 32 位配置。读和写都等待两拍。 |

每个地址相差 4 字节，因为这里把三个 32 位寄存器放在连续的字地址上。`PADDR=0x08` 访问第三个寄存器，写在这个寄存器里的值由 `PWDATA` 决定。

![单外设 CONTROL 的写入和紧接着的读回](single-peripheral/waves/control-timing.svg)

| 上升沿 | `PSEL / PENABLE / PREADY` | 读写方向和本拍动作 |
| --- | --- | --- |
| 45 ns | `1 / 0 / 0` | 写 Setup。`PADDR=0x00`，`PWDATA=0x0000_0003`。 |
| 55 ns | `1 / 1 / 1` | 写完成。沿后 `enable_o=1`、`start_o=1`。 |
| 65 ns | `1 / 0 / 0` | 读 Setup。`PWRITE=0`，同一外设的 `PSEL` 仍是 1。沿后 `start_o=0`。 |
| 75 ns | `1 / 1 / 1` | 读完成，TB 采到 `PRDATA=0x0000_0001`。 |

**为什么写 3，读回 1？** `0x3` 的低两位都是 1。写入时，bit 0 被存进 `enable_o`，bit 1 用来触发一拍 `start_o`。读路径用 `{31'b0, enable_o}` 组装 32 位返回值，高 31 位都是 0，最低位是刚才保存的使能位。

**为什么 `always_comb` 就能给读数据？** 它按 `PADDR` 选择当前值，并把值送到 `PRDATA`。地址和状态变化时，线上值就可能跟着变化。TB 依然要等读完成沿才取数。图上的斜纹表示该阶段忽略那条数据线，例如写访问时的 `PRDATA`。 `STATUS` 也走这条组合读路径，95 ns 读到 `busy_i=0`，TB 把 `busy_i` 拉高后，115 ns 读到 1。 [对照 RTL 的组合读路径](rtl/apb_npu_regs.sv#L45-L53) · [CONTROL 图的 WaveJSON](single-peripheral/waves/control-timing.json)

## 4. 第二笔跟着看 CONFIG 的两拍等待

![单外设 CONFIG 的两拍等待写入和读回](single-peripheral/waves/config-timing.svg)

写的是 `PADDR=0x08`，`PWDATA=0x1234_5678`。条件 `setup_phase && config_sel` 在 Setup 沿把 `waits_left` 装成 2。随后每个未就绪的 CONFIG Access 沿减 1。

| 上升沿 | 采到的 `PSEL / PENABLE / PREADY` | `waits_left` 沿前 → 沿后 | 本拍结果 |
| --- | --- | --- | --- |
| 125 ns | `1 / 0 / 0` | `0 → 2` | 写 Setup，装载计数。 |
| 135 ns | `1 / 1 / 0` | `2 → 1` | 第一拍等待，`config_o` 还是 0。 |
| 145 ns | `1 / 1 / 0` | `1 → 0` | 第二拍等待，`config_o` 还是 0。 |
| 155 ns | `1 / 1 / 1` | `0 → 0` | 写完成，沿后 `config_o=0x1234_5678`。 |

**145 ns 的陷阱**。上升沿采样时，`waits_left` 还是 1，所以 `PREADY` 还是 0。沿后计数更新为 0，组合逻辑才把 `PREADY` 拉高。Vivado 可能在同一个时间戳画出计数变化和 `PREADY` 跳变。判断传输时沿着上升沿往左看，**155 ns 才是写入沿**。

随后 165 ns 读 Setup 再装载 2，175 ns 和 185 ns 等待，195 ns 读完成，采到已保存的 `0x1234_5678`。例程的等待条件使用 `config_sel`，所以读和写都会走同一个计数器。 [对照等待计数 RTL](rtl/apb_npu_regs.sv#L55-L63) · [CONFIG 图的 WaveJSON](single-peripheral/waves/config-timing.json)

## 5. 第三笔跟着看写 STATUS 为什么报错

215 ns，TB 尝试写只读 STATUS。拿这笔和 145 ns 的等待对比。

| 上升沿 | `PREADY` | `PSLVERR` | 请求方怎么处理 |
| --- | --- | --- | --- |
| 145 ns，写 CONFIG | 0 | 0 | 还在等待，继续保持本笔请求。 |
| 215 ns，写 STATUS | 1 | 1 | 本笔已经完成，按错误处理。 |

外设的 `invalid_access` 检查两类地址和权限错误。地址完全没有命中寄存器，或者地址命中 STATUS 且 `PWRITE=1`，都会判错。然后用 `transfer_done` 控制何时报告。

```systemverilog
assign invalid_access = !(control_sel || status_sel || config_sel)
                     || (status_sel && pwrite);
assign pslverr        = transfer_done && invalid_access;
```

本例的写入口要求 `!pslverr`，所以非法写不会改状态。**这一点是外设自己的设计约定**，APB 的错误响应允许外设自行定义副作用。255 ns 还有一笔未映射读，`PRDATA` 恰好是默认值 0。由于 `PSLVERR=1`，它代表读失败。 [XSim 基准日志](single-peripheral/results/xsim.log) · [Arm APB 规范 §3.4](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=25)

## 6. 读完再打开 Vivado

1. 在 Vivado 把 `apb_npu_regs.sv` 加入 **Design Sources**，把 `tb_apb_npu_regs.sv` 加入 **Simulation Sources**。将 **`tb_apb_npu_regs`** 设为仿真顶层，运行 Behavioral Simulation 后点 **Run All**。 [RTL](rtl/apb_npu_regs.sv) · [Testbench](single-peripheral/tb_apb_npu_regs.sv) · [单外设实验步骤](single-peripheral/README.md#用-vivado-xsim-看波形)
2. 在波形先放 `pclk`、`presetn`、`psel`、`penable` 和 `pready`，找出 **55 ns** 的写完成沿。再加 `paddr`、`pwrite`、`pwdata`、`prdata`、`start_o`，解释为什么 75 ns 读回 1。
3. 到 **125–155 ns** 放大查看 `dut/waits_left` 和 `config_o`。先在纸上标记两个等待沿和真正的写入沿，再对照 Vivado。接着查看 **215 ns**，确认 `PREADY` 和 `PSLVERR` 可以同时为 1。
4. 在 Testbench 找下面这行，依次对应写方向、地址、写值、预期等待拍数、预期错误和预期读值。这是写访问，最后一个读值参数作占位。TB 在下降沿驱动、上升沿检查总线，在沿后延迟 1 ns 检查寄存器更新。基准的结束标志为 `PASS: 12 APB transfers checked`。 [原始 VCD](single-peripheral/waves/apb.vcd)

```systemverilog
transfer(1, 32'h08, 32'h1234_5678, 2, 0, 32'h0);
```

## 7. 单外设读通后，再看四外设

四个外设复用同一个 `apb_npu_regs`，所以每一路都用本地偏移 `0x00`、`0x04`、`0x08`。前面的译码器把上游地址拆开。比如 `0x1004` 的页号是 1，选中 B，`psel_targets=4'b0010`。低 12 位的 `0x004` 转成 B 看到的本地地址 `0x04`。响应 MUX 再把 B 的 `PREADY`、`PRDATA` 和 `PSLVERR` 送回上游。

![四外设波形中从 A 的 CONFIG 写切到 B 的 STATUS 读](multi-peripheral/waves/peripheral-switch.svg)

| 上升沿 | 上游地址 | `psel_targets[3:0]` | 正在做什么 |
| --- | --- | --- | --- |
| 95 ns | `0x0008` | `0001` | A 的 CONFIG 写完成。 |
| 105 ns | `0x1004` | `0010` | 采到 B 的读 Setup，B 看到本地偏移 `0x04`。 |
| 115 ns | `0x1004` | `0010` | B 的 STATUS 读完成，返回 1。 |

这段波形的 **上游** `PSEL` 一直为 1，代表请求连续进入译码器。**下游**片选从 A 切到 B。新传输仍要有一个 `PENABLE=0` 的 Setup。 [四外设实验和实际波形](multi-peripheral/README.md#4-对照实测波形) · [对照译码与响应 MUX](multi-peripheral/apb_decoder_mux.sv)

## 自测

1. 上升沿采到 `PSEL=1`、`PENABLE=0`、`PREADY=1`。这是哪个阶段？现在可以写寄存器吗？
2. 写访问在 Access 等了两拍。请求方需要保持哪五根信号？
3. 145 ns 沿后 `PREADY` 已经变成 1，为什么 `config_o` 仍是 0？
4. 为什么写 CONTROL 的 `0x3`，读回来是 `0x1`？
5. `PREADY=1`、`PSLVERR=1` 的选中 Access 上升沿是否还需要等待？
6. 四外设中 `0x3008` 会访问谁的哪个寄存器？应看到哪组片选？

<details>
<summary>做完再展开答案</summary>

1. Setup。下一拍进入 Access，等到 `PSEL/PENABLE/PREADY` 同时为 1 的上升沿才完成。
2. `PSEL`、`PENABLE`、`PADDR`、`PWRITE`、`PWDATA`。
3. 145 ns 沿上采到的是旧的 `PREADY=0`。155 ns 才采到 1 并提交写入。
4. bit 0 被保存，bit 1 用于触发一拍 `start_o`。读路径只返回使能位。
5. 结束本次访问并处理错误。
6. D 的 CONFIG，本地偏移 `0x08`，片选为 `4'b1000`。

</details>

## APB4、APB5 信号速查

<details>
<summary>基础实验做熟后再查版本扩展</summary>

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

</details>

[开始单外设仿真](single-peripheral/README.md#用-vivado-xsim-看波形) · [查看 AMBA 学习计划](../AMBA.md)
