# Night Slashers - Analogue Pocket timing constraints
#   general[0] clk_sys 96 MHz, [2] clk_vid 96/14 MHz, [3] clk_vid 90 deg, [4] SDRAM pin clock 96 MHz ~214 deg
set pll {ic|mp1|mf_pllbase_inst|altera_pll_i|general[*].gpll~PLL_OUTPUT_COUNTER|divclk}
set sys {ic|mp1|mf_pllbase_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk}
set_clock_groups -asynchronous -group { bridge_spiclk } -group { clk_74a } -group { clk_74b } -group [get_clocks $pll]
derive_clock_uncertainty

# Pocket SDRAM AS4C32M16MSA-6BIN (1.8 V mobile SDR, CL3)
create_generated_clock -name dram_clk -source [get_pins {ic|mp1|mf_pllbase_inst|altera_pll_i|general[4].gpll~PLL_OUTPUT_COUNTER|divclk}] [get_ports {dram_clk}]
set dram_out [get_ports {dram_a[*] dram_ba[*] dram_dqm[*] dram_dq[*] dram_ras_n dram_cas_n dram_we_n}]
set_output_delay -clock dram_clk -max  2.3 $dram_out
set_output_delay -clock dram_clk -min -1.3 $dram_out
set_input_delay  -clock dram_clk -max  6.1 [get_ports {dram_dq[*]}]
set_input_delay  -clock dram_clk -min  2.5 [get_ports {dram_dq[*]}]
set_multicycle_path -setup -end 2 -from [get_clocks {dram_clk}] -to [get_clocks $sys]
set_multicycle_path -hold  -end 0 -from [get_clocks {dram_clk}] -to [get_clocks $sys]

# PSRAM and SRAM are asynchronous; their state machines leave whole clocks of margin around every edge
set_false_path -to   [get_ports {cram0_* cram1_* sram_*}]
set_false_path -from [get_ports {cram0_dq[*] cram1_dq[*] sram_dq[*]}]

# Menu switches only change while the player is in the menu
set_false_path -from [get_registers {*ic|dsw_s[*]}]

# --- game rules, from the MiSTer project's Template.sdc
set_multicycle_path -setup -to [get_registers {*jt51_pg:u_pg|*}] 13
set_multicycle_path -hold  -to [get_registers {*jt51_pg:u_pg|*}] 12
set_multicycle_path -setup -to [get_registers {*jt51_eg:u_eg|*}] 13
set_multicycle_path -hold  -to [get_registers {*jt51_eg:u_eg|*}] 12
set_multicycle_path -setup -to [get_registers {*jt51_op:u_op|*}] 13
set_multicycle_path -hold  -to [get_registers {*jt51_op:u_op|*}] 12
# POCKET: the enable pulse itself lasts one clock, so it must arrive in one
set_multicycle_path -setup -from [get_registers {*board|ce_ym_p1}] -to [get_registers {*jt51_pg:u_pg|* *jt51_eg:u_eg|* *jt51_op:u_op|*}] 1
set_multicycle_path -hold  -from [get_registers {*board|ce_ym_p1}] -to [get_registers {*jt51_pg:u_pg|* *jt51_eg:u_eg|* *jt51_op:u_op|*}] 0
set_false_path -from [get_registers {*reset_hold_cnt[*]}]
set_multicycle_path -setup -from [get_registers {*HUC6280_CPU:*|*}] -to [get_registers {*HUC6280_CPU:*|*}] 4
set_multicycle_path -hold  -from [get_registers {*HUC6280_CPU:*|*}] -to [get_registers {*HUC6280_CPU:*|*}] 3
set_multicycle_path -setup -from [get_registers {*u_arm|u_decode|*}] -to [get_registers {*u_arm|u_decode|*}] 3
set_multicycle_path -hold  -from [get_registers {*u_arm|u_decode|*}] -to [get_registers {*u_arm|u_decode|*}] 2
set_multicycle_path -setup -from [get_registers {*u_arm|u_execute|*}] -to [get_registers {*u_arm|u_execute|*}] 3
set_multicycle_path -hold  -from [get_registers {*u_arm|u_execute|*}] -to [get_registers {*u_arm|u_execute|*}] 2
set_multicycle_path -setup -from [get_registers {*u_arm|u_decode|*}] -to [get_registers {*u_arm|u_execute|*}] 3
set_multicycle_path -hold  -from [get_registers {*u_arm|u_decode|*}] -to [get_registers {*u_arm|u_execute|*}] 2
set_multicycle_path -setup -from [get_registers {*u_arm|u_execute|*}] -to [get_registers {*u_arm|u_decode|*}] 3
set_multicycle_path -hold  -from [get_registers {*u_arm|u_execute|*}] -to [get_registers {*u_arm|u_decode|*}] 2
set_multicycle_path -setup -from [get_registers {*u_copro156|*}] -to [get_registers {*u_copro156|*}] 3
set_multicycle_path -hold  -from [get_registers {*u_copro156|*}] -to [get_registers {*u_copro156|*}] 2
set_multicycle_path -setup -from [get_registers {*u_arm|u_execute|*}] -to [get_registers {*u_copro156|*}] 3
set_multicycle_path -hold  -from [get_registers {*u_arm|u_execute|*}] -to [get_registers {*u_copro156|*}] 2
set_multicycle_path -setup -from [get_registers {*u_copro156|*}] -to [get_registers {*u_arm|u_execute|*}] 3
set_multicycle_path -hold  -from [get_registers {*u_copro156|*}] -to [get_registers {*u_arm|u_execute|*}] 2
set_multicycle_path -setup -from [get_registers {*u_arm|u_decode|*}] -to [get_registers {*u_copro156|*}] 3
set_multicycle_path -hold  -from [get_registers {*u_arm|u_decode|*}] -to [get_registers {*u_copro156|*}] 2
# POCKET: the decimal unit steps every clock, so the three-clock copro rule above does not hold for it. Only its
# inputs cr[] -> bcd_v* (written a whole CPU tick earlier) keep three clocks; the multiply has two.
set_multicycle_path -setup -from [get_registers {*u_copro156|bcd_*}] -to [get_registers {*u_copro156|*}] 1
set_multicycle_path -hold  -from [get_registers {*u_copro156|bcd_*}] -to [get_registers {*u_copro156|*}] 0
set_multicycle_path -setup -from [get_registers {*u_copro156|bcd_v*}] -to [get_registers {*u_copro156|bcd_prod*}] 2
set_multicycle_path -hold  -from [get_registers {*u_copro156|bcd_v*}] -to [get_registers {*u_copro156|bcd_prod*}] 1
# POCKET: a23_wishbone holds still for the two clocks before each CPU tick (arm_cpu_wrapper.sv)
foreach to {u_arm|u_execute u_arm|u_decode u_copro156} {
    set_multicycle_path -setup -from [get_registers {*u_wishbone|*}] -to [get_registers "*${to}|*"] 3
    set_multicycle_path -hold  -from [get_registers {*u_wishbone|*}] -to [get_registers "*${to}|*"] 2
}
# ... and steps only on the tick and every second clock after it
foreach from {u_arm|u_execute u_arm|u_decode u_wishbone} {
    set_multicycle_path -setup -from [get_registers "*${from}|*"] -to [get_registers {*u_wishbone|*}] 2
    set_multicycle_path -hold  -from [get_registers "*${from}|*"] -to [get_registers {*u_wishbone|*}] 1
}
# POCKET: HuC6280 registers move only on EN (12 clocks apart or more); CPU_DI is only read at the next EN
set_multicycle_path -setup -from [get_registers {*HUC6280_CPU:*|*}] -to [get_registers {*HUC6280:u_cpu|CPU_DI[*]}] 2
set_multicycle_path -hold  -from [get_registers {*HUC6280_CPU:*|*}] -to [get_registers {*HUC6280:u_cpu|CPU_DI[*]}] 1
set VID_FROM {*game|ace_regs* *game|pal_buf_top* *game|pal_buf_bot* *game|pal_buf_at* *game|pal_dma_wr_en* *game|top_pal_idx_r* *game|bot_pal_idx_r* *game|at_idx_r* *game|at_en_r* *game|at_alpha_r* *game|ns_pri_reg* *game|*blend* *game|*alpha*}
set VID_TO {*board|rgb_out_q* *game|top_pal_idx_r* *game|bot_pal_idx_r* *game|at_idx_r* *game|at_en_r* *game|at_alpha_r* *game|at_en_d* *game|at_alpha_d* *game|at_raw_d* *game|rgb_out_q*}
set_multicycle_path -setup -from [get_registers $VID_FROM] -to [get_registers $VID_TO] 7
set_multicycle_path -hold  -from [get_registers $VID_FROM] -to [get_registers $VID_TO] 6

# The fitter aims for extra hold margin; sign-off does not use it.
if {[string match "quartus_fit*" $::quartus(nameofexecutable)]} { set_clock_uncertainty -hold -add 0.200 -from [get_clocks $sys] -to [get_clocks $sys] }
