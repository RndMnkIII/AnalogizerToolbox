# Lo ejecuta el analizador de tiempos al compilar (ver ap_core.qsf).  Solo
# escribe en el log las rutas con slack negativo, para saber cual falla sin
# tener que abrir Quartus.
if {[catch {
    foreach_in_collection oc [get_available_operating_conditions] {
        set_operating_conditions $oc
        update_timing_netlist
        report_timing -setup -npaths 5 -less_than_slack 0 -detail summary -stdout
        report_timing -hold  -npaths 5 -less_than_slack 0 -detail summary -stdout
    }
} msg]} {
    post_message -type warning "timing_failures.tcl: $msg"
}
