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

# alveo u55c: CONFIG.PRIM_IN_FREQ {300.000}
# zcu106: CONFIG.PRIM_IN_FREQ {200.000}
set_property -dict [list \
                        CONFIG.USE_PHASE_ALIGNMENT {false} \
                        CONFIG.PRIM_SOURCE {No_buffer} \
                        CONFIG.PRIM_IN_FREQ {200.000} \
                        CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {100.000} \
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


##### clock synchronizer for axi stream signals (matrix C - row pointer)
create_ip -name axis_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 1.1 \
    -module_name axis_cdc_sync_mc_rptr \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.TDATA_NUM_BYTES {16} \
                        CONFIG.IS_ACLK_ASYNC {1} \
                        CONFIG.SYNCHRONIZATION_STAGES {3}] \
    [get_ips axis_cdc_sync_mc_rptr]

generate_target all [get_files ./${IP_DIR}/axis_cdc_sync_mc_rptr/axis_cdc_sync_mc_rptr.xci]


##### clock synchronizer for axi stream signals (matrix C - column-value)
create_ip -name axis_clock_converter \
    -vendor xilinx.com \
    -library ip \
    -version 1.1 \
    -module_name axis_cdc_sync_mc_cv \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.TDATA_NUM_BYTES {32} \
                        CONFIG.IS_ACLK_ASYNC {1} \
                        CONFIG.SYNCHRONIZATION_STAGES {3}] \
    [get_ips axis_cdc_sync_mc_cv]

generate_target all [get_files ./${IP_DIR}/axis_cdc_sync_mc_cv/axis_cdc_sync_mc_cv.xci]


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


##### FP Multiplier
create_ip -name floating_point \
    -vendor xilinx.com \
    -library ip \
    -version 7.1 \
    -module_name mulfp32_1 \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.A_Precision_Type {Single} \
                        CONFIG.Axi_Optimize_Goal {Resources} \
                        CONFIG.C_A_Exponent_Width {8} \
                        CONFIG.C_A_Fraction_Width {24} \
                        CONFIG.C_Latency {4} \
                        CONFIG.C_Mult_Usage {Full_Usage} \
                        CONFIG.C_Rate {1} \
                        CONFIG.C_Result_Exponent_Width {8} \
                        CONFIG.C_Result_Fraction_Width {24} \
                        CONFIG.Component_Name {mulfp32_1} \
                        CONFIG.Flow_Control {Blocking} \
                        CONFIG.Has_ARESETn {true} \
                        CONFIG.Has_RESULT_TREADY {true} \
                        CONFIG.Maximum_Latency {false} \
                        CONFIG.Operation_Type {Multiply} \
                        CONFIG.Result_Precision_Type {Single}] \
    [get_ips mulfp32_1]

generate_target all [get_files ./${IP_DIR}/mulfp32_1/mulfp32_1.xci]


##### FP Accumulator
create_ip -name floating_point \
    -vendor xilinx.com \
    -library ip \
    -version 7.1 \
    -module_name accfp32_1 \
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.A_Precision_Type {Single} \
                        CONFIG.Add_Sub_Value {Add} \
                        CONFIG.C_A_Exponent_Width {8} \
                        CONFIG.C_A_Fraction_Width {24} \
                        CONFIG.C_Accum_Input_Msb {32} \
                        CONFIG.C_Accum_Lsb {-149} \
                        CONFIG.C_Accum_Msb {64} \
                        CONFIG.C_Latency {5} \
                        CONFIG.C_Mult_Usage {Full_Usage} \
                        CONFIG.C_Rate {1} \
                        CONFIG.C_Result_Exponent_Width {8} \
                        CONFIG.C_Result_Fraction_Width {24} \
                        CONFIG.Component_Name {accfp32_1} \
                        CONFIG.Has_ARESETn {true} \
                        CONFIG.Has_A_TLAST {true} \
                        CONFIG.Maximum_Latency {false} \
                        CONFIG.Operation_Type {Accumulator} \
                        CONFIG.RESULT_TLAST_Behv {Pass_A_TLAST} \
                        CONFIG.Result_Precision_Type {Single}] \
    [get_ips accfp32_1]

generate_target all [get_files ./${IP_DIR}/accfp32_1/accfp32_1.xci]


##### float 32  Adder for Adder Network (float adder 1)
create_ip -name floating_point \
    -vendor xilinx.com \
    -library ip \
    -version 7.1 \
    -module_name addfp32_0\
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.A_Precision_Type {Single} \
                        CONFIG.Add_Sub_Value {Add} \
                        CONFIG.C_A_Exponent_Width {8} \
                        CONFIG.C_A_Fraction_Width {24} \
                        CONFIG.C_Accum_Input_Msb {15} \
                        CONFIG.C_Accum_Lsb {-24} \
                        CONFIG.C_Accum_Msb {32} \
                        CONFIG.C_Has_OVERFLOW {false} \
                        CONFIG.C_Latency {4} \
                        CONFIG.C_Mult_Usage {Full_Usage} \
                        CONFIG.C_Rate {1} \
                        CONFIG.C_Result_Exponent_Width {8} \
                        CONFIG.C_Result_Fraction_Width {24} \
                        CONFIG.Component_Name {addfp32_0} \
                        CONFIG.Has_ARESETn {true} \
                        CONFIG.Maximum_Latency {false} \
                        CONFIG.Result_Precision_Type {Single}] \
    [get_ips addfp32_0]

generate_target all [get_files ./${IP_DIR}/addfp32_0/addfp32_0.xci]


##### float 32  Adder for Coo Adder (float adder 2)
create_ip -name floating_point \
    -vendor xilinx.com \
    -library ip \
    -version 7.1 \
    -module_name addfp32_1\
    -dir ./${IP_DIR}

set_property -dict [list \
                        CONFIG.A_Precision_Type {Single} \
                        CONFIG.Add_Sub_Value {Add} \
                        CONFIG.C_A_Exponent_Width {8} \
                        CONFIG.C_A_Fraction_Width {24} \
                        CONFIG.C_Accum_Input_Msb {15} \
                        CONFIG.C_Accum_Lsb {-24} \
                        CONFIG.C_Accum_Msb {32} \
                        CONFIG.C_Has_OVERFLOW {false} \
                        CONFIG.C_Latency {4} \
                        CONFIG.C_Mult_Usage {Full_Usage} \
                        CONFIG.C_Rate {1} \
                        CONFIG.C_Result_Exponent_Width {8} \
                        CONFIG.C_Result_Fraction_Width {24} \
                        CONFIG.Component_Name {addfp32_1} \
                        CONFIG.Has_ARESETn {true} \
                        CONFIG.Maximum_Latency {false} \
                        CONFIG.Result_Precision_Type {Single}] \
    [get_ips addfp32_1]

generate_target all [get_files ./${IP_DIR}/addfp32_1/addfp32_1.xci]
