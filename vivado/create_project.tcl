set root [file normalize [file join [file dirname [info script]] ..]]

create_project mirage [file join $root vivado mirage] -part xc7a100tcsg324-1 -force

foreach f [glob [file join $root src *.vhd]] {
    add_files -norecurse $f
}
add_files -fileset constrs_1 -norecurse [file join $root constraints BoardTop.xdc]
add_files -fileset sim_1 -norecurse [file join $root tb alarm_controller_tb.vhd]

set_property file_type {VHDL 2008} [get_files *.vhd]

set_property top BoardTop [get_filesets sources_1]
set_property top alarm_controller_tb [get_filesets sim_1]
set_property top_lib xil_defaultlib [get_filesets sim_1]
set_property generic {SCENARIO=0} [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {3us} -objects [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

source [file join $root vivado mirage.tcl]

puts "MIRAGE project ready"
