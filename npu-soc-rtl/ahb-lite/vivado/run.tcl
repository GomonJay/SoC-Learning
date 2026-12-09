set tb /tb_ahb_lite_npu_regs
set signals [list \
    $tb/hclk $tb/hresetn $tb/hsel $tb/htrans $tb/haddr \
    $tb/hwrite $tb/hsize $tb/hburst $tb/hwdata $tb/hrdata \
    $tb/hready $tb/hreadyout $tb/hresp $tb/busy_i \
    $tb/enable_o $tb/start_o $tb/config_o \
    $tb/dut/data_addr $tb/dut/data_write $tb/dut/waits_left]

foreach signal $signals {
    add_wave $signal
}
save_wave_config vivado/ahb_lite.wcfg

file mkdir waves
open_vcd waves/ahb_lite.vcd
log_vcd $signals
run all
close_vcd
quit
