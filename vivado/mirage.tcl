set_property -name {xsim.simulate.runtime} -value {1ns} -objects [get_filesets sim_1]

proc mirageWaves {} {
    add_wave -radix bin /alarm_controller_tb/dut/controller/currentState
    add_wave /alarm_controller_tb/dut/controller/strikeCount
    add_wave /alarm_controller_tb/dut/controller/lockLatch
}

proc mirage {n} {
    catch {close_sim -force}
    set_property generic "SCENARIO=$n" [get_filesets sim_1]
    launch_simulation
    mirageWaves
    run all
}

proc peek {n t} {
    catch {close_sim -force}
    set_property generic "SCENARIO=$n" [get_filesets sim_1]
    launch_simulation
    mirageWaves
    run $t
}

puts "MIRAGE commands ready => mirage 3 runs scenario 3, peek 6 2us runs scenario 6 for 2 us"
