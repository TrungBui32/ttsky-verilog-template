# Keep all core/reset/enable paths timed. External clock: 10 MHz, 50% duty.
source $::env(SCRIPTS_DIR)/base.sdc
# APS6404L SD1 is launched after SCK falls and captured on clk rising.
# Budget 25 ns from chip clock falling edge through SCK output, board,
# memory clock-to-output and return wire. Minimum 0 ns is conservative for hold.
# Board wiring/device must satisfy this external round-trip budget.
set_input_delay -clock [get_clocks clk] -clock_fall -max 25 [get_ports {uio_in[2]}]
set_input_delay -clock [get_clocks clk] -clock_fall -min 0 [get_ports {uio_in[2]}]
