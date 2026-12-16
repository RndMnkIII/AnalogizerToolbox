#
# user core constraints
#
# Las salidas 0 (6 MHz), 1 (6 MHz +90), 3 y 4 (48 MHz) del PLL van en el MISMO
# grupo: el video pasa de 6 a 48 MHz (Analogizer) y Quartus debe analizar ese
# camino, no ignorarlo como asincrono.
#
set_clock_groups -asynchronous \
 -group { bridge_spiclk } \
 -group { clk_74a } \
 -group { clk_74b } \
 -group { ic|mp1|mf_pllbase_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk \
          ic|mp1|mf_pllbase_inst|altera_pll_i|general[1].gpll~PLL_OUTPUT_COUNTER|divclk \
          ic|mp1|mf_pllbase_inst|altera_pll_i|general[3].gpll~PLL_OUTPUT_COUNTER|divclk \
          ic|mp1|mf_pllbase_inst|altera_pll_i|general[4].gpll~PLL_OUTPUT_COUNTER|divclk }

# Cruces de clk_sys48 (PLL 3) a clk_vid (PLL 0).  Los dos relojes se analizan
# juntos, pero estos destinos no necesitan comprobar el hold: son la primera
# etapa de un sincronizador (synch_3) o datos de la GunCon que estan quietos
# cuando se capturan (protocolo de alternancia).  Sin esto, el ajuste puede
# fallar por unos pocos ps segun donde coloque la logica.  El setup se mantiene,
# asi que el retardo sigue acotado.
set_false_path -hold \
 -from [get_clocks {ic|mp1|mf_pllbase_inst|altera_pll_i|general[3].gpll~PLL_OUTPUT_COUNTER|divclk}] \
 -to [get_registers {
    ic|s11|stage_1* ic|s12|stage_1* ic|s13|stage_1* ic|s14|stage_1* ic|s18|stage_1*
    ic|u_ui|u_gun|tgl_s[0] ic|u_ui|u_gun|ok_r* ic|u_ui|u_gun|id_r* ic|u_ui|u_gun|port_r*
    ic|u_ui|u_gun|btn_r* ic|u_ui|u_gun|x_r* ic|u_ui|u_gun|y_r*
 }]
