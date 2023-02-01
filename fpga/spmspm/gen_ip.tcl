##### output directory
set IP_DIR "vivado_ip"


##### device
set_part [lindex $argv 0]


##### clock generator
create_ip -name clk_wiz \
    -vendor xilinx.com \
    -library ip \
    -version 6.0 \
    -module_name clk_wiz_0 \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.USE_PHASE_ALIGNMENT {false} \
                        CONFIG.PRIM_SOURCE {No_buffer} \
                        CONFIG.PRIM_IN_FREQ {300.000} \
                        CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {300.000} \
                        CONFIG.USE_RESET {false} \
                        CONFIG.CLKOUT1_DRIVES {Buffer} \
                        CONFIG.RESET_PORT {resetn}] \
    [get_ips clk_wiz_0]

generate_target all [get_files ./${IP_DIR}/clk_wiz_0/clk_wiz_0.xci]


##### clock synchronizer for axi lite signals
create_ip -name axi_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 2.1 \
    -module_name axil_clk_converter \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.PROTOCOL {AXI4LITE} \
                        CONFIG.ADDR_WIDTH {12} \
                        CONFIG.SYNCHRONIZATION_STAGES {3} \
                        CONFIG.DATA_WIDTH {32} \
                        CONFIG.ID_WIDTH {0} \
                        CONFIG.AWUSER_WIDTH {0} \
                        CONFIG.ARUSER_WIDTH {0} \
                        CONFIG.RUSER_WIDTH {0} \
                        CONFIG.WUSER_WIDTH {0} \
                        CONFIG.BUSER_WIDTH {0}] \
    [get_ips axil_clk_converter]

generate_target all [get_files ./${IP_DIR}/axil_clk_converter/axil_clk_converter.xci]


##### clock synchronizer for axi stream signals (input data)
create_ip -name axis_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 1.1 \
    -module_name axis_clk_converter_slv \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.TDATA_NUM_BYTES {16} \
                        CONFIG.IS_ACLK_ASYNC {1} \
                        CONFIG.SYNCHRONIZATION_STAGES {3}] \
    [get_ips axis_clk_converter_slv]

generate_target all [get_files ./${IP_DIR}/axis_clk_converter_slv/axis_clk_converter_slv.xci]


##### clock synchronizer for axi stream signals (output data)
create_ip -name axis_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 1.1 \
    -module_name axis_clk_converter_mst \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.TDATA_NUM_BYTES {128} \
                        CONFIG.IS_ACLK_ASYNC {1} \
                        CONFIG.SYNCHRONIZATION_STAGES {3}] \
    [get_ips axis_clk_converter_mst]

generate_target all [get_files ./${IP_DIR}/axis_clk_converter_mst/axis_clk_converter_mst.xci]

