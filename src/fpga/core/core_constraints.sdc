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
