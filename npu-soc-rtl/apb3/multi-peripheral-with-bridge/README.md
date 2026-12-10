# AXI4-Lite 转 APB3 · 四外设实验

[四外设 APB 实验](../multi-peripheral/README.md)的输入已经是 `PSEL`、`PENABLE` 和 `PADDR`。这一版把入口换成 AXI4-Lite，由桥生成 APB 的 Setup 和 Access，再把响应送回 AXI。

```text
AXI4-Lite 请求方
   │  AW / W / B、AR / R
   ▼
axi_lite_to_apb3         协议转换、等待和响应缓冲
   │  APB3
   ▼
apb_four_peripherals     地址译码和响应选择
   ├── A  0x0000–0x0FFF
   ├── B  0x1000–0x1FFF
   ├── C  0x2000–0x2FFF
   └── D  0x3000–0x3FFF
```

## 代码阅读顺序

1. [axi_lite_apb_four_peripherals.sv](axi_lite_apb_four_peripherals.sv) 把桥的 APB 端口接到原来的四外设顶层。两侧共用时钟和低有效复位。
2. [axi_lite_to_apb3.sv](axi_lite_to_apb3.sv) 分别保存 AW 地址和 W 数据，凑齐后发起 APB 写。读请求使用 AR 地址。未凑齐的写可以留在缓冲里，桥先处理读请求。
3. [apb_decoder_mux.sv](../multi-peripheral/apb_decoder_mux.sv) 对 APB 地址做译码。例如全局地址 `0x3008` 选中 D，D 收到本地地址 `0x08`，访问自己的 CONFIG。

`PADDR[31:12]` 用来选外设，`PADDR[11:0]` 用来选该外设内的寄存器。也可以在每个外设里比较全局地址。本实验集中生成片选，因此 A 到 D 都能把 `0x08` 当作 CONFIG，并共用一份寄存器 RTL。返回的 `PRDATA/PREADY/PSLVERR` 也用同一个片选来选择。

## 一笔写怎样经过桥

用全字写访问 D 的 CONFIG 时，可以在波形中按下面的顺序追踪。同一拍的信号值以时钟上升沿采样到的值为准。

| 阶段 | AXI4-Lite 一侧 | APB3 一侧 |
| --- | --- | --- |
| 收集请求 | AW、W 各自在 `VALID && READY` 的上升沿握手，可以先后到达。 | 等待写地址和数据凑齐。 |
| Setup | 桥已保存本笔写地址、数据和字节选通。 | `PSEL=1`，`PENABLE=0`，D 的 CONFIG 等待计数装入 2。 |
| Access 等待 | 桥等待下游响应。 | `PENABLE=1`，D 的 `PREADY` 在两个采样沿为 0，桥保持地址、方向和写数据。 |
| Access 完成 | 桥在完成沿保存响应，随后置 `BVALID=1`。 | `PSEL`、`PENABLE`、`PREADY` 都为 1，D 在该沿更新 CONFIG。 |
| 回应 AXI | 桥保持 `BVALID/BRESP`，直到请求方以 `BREADY` 接收。 | 本次 APB 传输已结束。 |

读请求完成时，桥在 APB 完成沿采样 `PRDATA`，随后通过 `RDATA` 返回。请求方暂时拉低 `RREADY` 时，桥保持 `RVALID`、`RDATA` 和 `RRESP`。下游的 `PSLVERR=1` 被转换成 AXI 的 `SLVERR`，错误读返回零。 [Arm APB 规范 §3.4](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3#page=25)

## 本实验的访问约定

- AXI 和 APB 同时钟。桥每次只执行一笔 APB 传输，等本笔 AXI 响应被接收再继续。空闲时，已经收齐 AW 和 W 的写优先。AW、W、AR 同拍首次握手时，桥先发读，再处理已经缓冲的写。
- 数据宽度为 32 位，读写地址按 4 字节对齐。非对齐访问在桥内返回 `SLVERR`。
- APB3 没有字节写选通。对齐写的 `WSTRB=1111` 转发到 APB，`0000` 在桥内以 `OKAY` 完成且无写入，其余掩码在桥内返回 `SLVERR`。 [Arm AXI4-Lite 规范 §B1.1.3](https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf#page=121)
- 此实验用固定的外设映射。AXI 的 `AWPROT/ARPROT` 不参与访问判定，APB 等待由目标的 `PREADY` 决定。

## 在 Vivado 中仿真

把这五个 RTL 文件加入 Vivado 的 **Design Sources**。

- [apb_npu_regs.sv](../rtl/apb_npu_regs.sv)
- [apb_decoder_mux.sv](../multi-peripheral/apb_decoder_mux.sv)
- [apb_four_peripherals.sv](../multi-peripheral/apb_four_peripherals.sv)
- [axi_lite_to_apb3.sv](axi_lite_to_apb3.sv)
- [axi_lite_apb_four_peripherals.sv](axi_lite_apb_four_peripherals.sv)

将 [tb_axi_lite_apb_four_peripherals.sv](tb_axi_lite_apb_four_peripherals.sv) 加入 **Simulation Sources**，设为仿真顶层，执行 **Run Behavioral Simulation → Run All**。

自检通过时，控制台显示 `PASS: 9 AXI writes, 9 AXI reads, 14 downstream APB transfers`。其中四笔由桥在内部完成，分别覆盖部分字节写、零掩码写、非对齐写和非对齐读。

在 `tb_axi_lite_apb_four_peripherals/dut` 里把 `psel`、`penable`、`paddr`、`pready` 和 `pslverr` 加入波形，再从 `dut/peripherals` 加入 `psel_targets`。对照 AXI 侧的 `AWVALID/AWREADY`、`WVALID/WREADY` 和 `BVALID/BREADY`，可以追踪一笔写怎样进入桥、在 APB 等待、再返回 AXI。

使用 Vivado 命令行时，可以在本实验目录运行以下命令。

```powershell
xvlog -sv ../rtl/apb_npu_regs.sv ../multi-peripheral/apb_decoder_mux.sv ../multi-peripheral/apb_four_peripherals.sv axi_lite_to_apb3.sv axi_lite_apb_four_peripherals.sv tb_axi_lite_apb_four_peripherals.sv
xelab -debug typical -s apb_bridge work.tb_axi_lite_apb_four_peripherals
xsim apb_bridge -runall
```

通过时控制台显示 `PASS: 9 AXI writes, 9 AXI reads, 14 downstream APB transfers`。其中四笔访问由桥直接回应。

完成控制路径后，接着用 AXI4-Stream 的一拍弹性缓冲练习数据握手和反压。 [下一项 AXI4-Stream 实验](../../axi4-stream/README.md)
