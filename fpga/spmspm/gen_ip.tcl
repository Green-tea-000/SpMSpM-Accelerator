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


##### clock synchronizer for axi stream signals (matrix A - row pointer)
##### cdc = clock domain crossing
create_ip -name axis_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 1.1 \
    -module_name axis_cdc_sync_mal_rptr \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.TDATA_NUM_BYTES {64} \
                        CONFIG.IS_ACLK_ASYNC {1} \
                        CONFIG.SYNCHRONIZATION_STAGES {3}] \
    [get_ips axis_cdc_sync_mal_rptr]

generate_target all [get_files ./${IP_DIR}/axis_cdc_sync_mal_rptr/axis_cdc_sync_mal_rptr.xci]


##### clock synchronizer for axi stream signals (matrix A - column-value)
create_ip -name axis_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 1.1 \
    -module_name axis_cdc_sync_mal_cv \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.TDATA_NUM_BYTES {64} \
                        CONFIG.IS_ACLK_ASYNC {1} \
                        CONFIG.SYNCHRONIZATION_STAGES {3}] \
    [get_ips axis_cdc_sync_mal_cv]

generate_target all [get_files ./${IP_DIR}/axis_cdc_sync_mal_cv/axis_cdc_sync_mal_cv.xci]


##### clock synchronizer for axi stream signals (matrix A - column-value block info)
create_ip -name axis_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 1.1 \
    -module_name axis_cdc_sync_mal_cv_info \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.TDATA_NUM_BYTES {1} \
                        CONFIG.IS_ACLK_ASYNC {1} \
                        CONFIG.SYNCHRONIZATION_STAGES {3}] \
    [get_ips axis_cdc_sync_mal_cv_info]

generate_target all [get_files ./${IP_DIR}/axis_cdc_sync_mal_cv_info/axis_cdc_sync_mal_cv_info.xci]


##### clock synchronizer for axi stream signals (matrix B - address)
create_ip -name axis_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 1.1 \
    -module_name axis_cdc_sync_mbl_addr \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.TDATA_NUM_BYTES {3} \
                        CONFIG.IS_ACLK_ASYNC {1} \
                        CONFIG.SYNCHRONIZATION_STAGES {3}] \
    [get_ips axis_cdc_sync_mbl_addr]

generate_target all [get_files ./${IP_DIR}/axis_cdc_sync_mbl_addr/axis_cdc_sync_mbl_addr.xci]


##### clock synchronizer for axi stream signals (matrix B - data)
create_ip -name axis_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 1.1 \
    -module_name axis_cdc_sync_mbl_data \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.TDATA_NUM_BYTES {64} \
                        CONFIG.IS_ACLK_ASYNC {1} \
                        CONFIG.SYNCHRONIZATION_STAGES {3}] \
    [get_ips axis_cdc_sync_mbl_data]

generate_target all [get_files ./${IP_DIR}/axis_cdc_sync_mbl_data/axis_cdc_sync_mbl_data.xci]


##### clock synchronizer for axi stream signals (output data)
create_ip -name axis_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 1.1 \
    -module_name axis_cdc_sync_dout \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.TDATA_NUM_BYTES {16} \
                        CONFIG.IS_ACLK_ASYNC {1} \
                        CONFIG.SYNCHRONIZATION_STAGES {3}] \
    [get_ips axis_cdc_sync_dout]

generate_target all [get_files ./${IP_DIR}/axis_cdc_sync_dout/axis_cdc_sync_dout.xci]


##### clock synchronizer for axi lite signals
create_ip -name axi_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 2.1 \
    -module_name axil_cdc_sync \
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
    [get_ips axil_cdc_sync]

generate_target all [get_files ./${IP_DIR}/axil_cdc_sync/axil_cdc_sync.xci]
