# Execute with OpenSTA or OpenROAD in a compatible environment.
# Required environment variables refer to the SAME placed/routed design and corner.
foreach v {LIBERTY NETLIST TOP SDC SPEF VCD} {
    if {![info exists ::env($v)]} { error "Missing environment variable $v" }
}
# LIBERTY can be a Tcl list of multiple library paths, if needed.
foreach lib $::env(LIBERTY) { read_liberty $lib }
read_verilog $::env(NETLIST)
link_design $::env(TOP)
read_sdc $::env(SDC)
read_spef $::env(SPEF)
read_vcd -scope tb_dsp/dut $::env(VCD)
report_power
