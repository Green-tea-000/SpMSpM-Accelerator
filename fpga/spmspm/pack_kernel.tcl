#########################################################################
set IP_DIR "vivado_ip"


#########################################################################
# step 1: create vivado project and add source files

# create ip project with part name in command line argvs
create_project krnl_main ./krnl_main -part [lindex $argv 0]

# RTL code
add_files -norecurse {
    ../postp/adder_layers.v
    ../postp/adder_layer.v
    ../postp/adder_network_float.v
    ../postp/barrel_shift.v
    ../postp/coo_adder_float_pipe.v
    ../postp/coo_adder_float.v
    ../postp/DeRunLength.v
    ../postp/float_adder_pipe.v
    ../postp/input_manager_post_merge.v
    ../postp/output_manager_idval.v
    ../postp/output_manager_ptrarr.v
    ../postp/post_process_top_als.v
    ../postp/sync_fifo_sim.v
    ../postp/write_counter.v
    ../postp/zero_counter.v
    ../postp/zero_eliminator.v
    ../accumulator.v
    ../axis_interface.sv
    ../cache.v
    ../cas.v
    ../data_serializer.v
    ../index_val_distributor.v
    ../krnl_main.sv
    ../krnl_main_axil_slave.sv
    ../lw_merge_node.v
    ../lw_merge_tree.v
    ../main.v
    ../main_wrapper.sv
    ../matrix_a_loader.v
    ../matrix_b_loader.v
    ../memory.v
    ../merge_fifo_set.v
    ../merge_network.v
    ../merge_node.v
    ../merge_tree.v
    ../multiplier.v
    ../mux_2to1.v
    ../pmcu.v
    ../pmcu_merge.v
    ../pmcu_mul.v
    ../pointer_index_converter.v
    ../round_robin_arbiter.v
    ../sync_fifo.v
}

# IPs
add_files -norecurse ../${IP_DIR}/clk_wiz_0/clk_wiz_0.xci
add_files -norecurse ../${IP_DIR}/axis_cdc_sync_mal_rptr/axis_cdc_sync_mal_rptr.xci
add_files -norecurse ../${IP_DIR}/axis_cdc_sync_mal_cv/axis_cdc_sync_mal_cv.xci
add_files -norecurse ../${IP_DIR}/axis_cdc_sync_mal_cv_info/axis_cdc_sync_mal_cv_info.xci
add_files -norecurse ../${IP_DIR}/axis_cdc_sync_mbl_addr/axis_cdc_sync_mbl_addr.xci
add_files -norecurse ../${IP_DIR}/axis_cdc_sync_mbl_data/axis_cdc_sync_mbl_data.xci
add_files -norecurse ../${IP_DIR}/axis_cdc_sync_mc_rptr/axis_cdc_sync_mc_rptr.xci
add_files -norecurse ../${IP_DIR}/axis_cdc_sync_mc_cv/axis_cdc_sync_mc_cv.xci
add_files -norecurse ../${IP_DIR}/axil_cdc_sync/axil_cdc_sync.xci
add_files -norecurse ../${IP_DIR}/mulfp32_1/mulfp32_1.xci
add_files -norecurse ../${IP_DIR}/accfp32_1/accfp32_1.xci
add_files -norecurse ../${IP_DIR}/addfp32_0/addfp32_0.xci
add_files -norecurse ../${IP_DIR}/addfp32_1/addfp32_1.xci

# constraints
add_files -norecurse ../krnl_main.xdc

update_compile_order -fileset sources_1

# create IP packaging project
ipx::package_project -root_dir ./krnl_main_ip -vendor xilinx.com -library user -taxonomy /UserIP -import_files -set_current true


#########################################################################
# step 2:
#   inference clock and reset signals
#   associate reset and AXI interface signals with clock

# inference clock and reset signals
ipx::infer_bus_interface ap_clk xilinx.com:signal:clock_rtl:1.0 [ipx::current_core]
ipx::infer_bus_interface ap_rst_n xilinx.com:signal:reset_rtl:1.0 [ipx::current_core]

# associate reset signal with clock
ipx::associate_bus_interfaces -clock ap_clk -reset ap_rst_n [ipx::current_core]

# associate AXI interface signals with clock
ipx::associate_bus_interfaces -busif axis_mal_rptr    -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mal_cv      -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mal_cv_info -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mbl_addr0   -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mbl_addr1   -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mbl_addr2   -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mbl_addr3   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr4   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr5   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr6   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr7   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr8   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr9   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr10  -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr11  -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr12  -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr13  -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr14  -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_addr15  -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mbl_data0   -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mbl_data1   -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mbl_data2   -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mbl_data3   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data4   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data5   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data6   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data7   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data8   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data9   -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data10  -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data11  -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data12  -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data13  -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data14  -clock ap_clk [ipx::current_core]
# ipx::associate_bus_interfaces -busif axis_mbl_data15  -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mc_rptr     -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mc_cv       -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axil_slv         -clock ap_clk [ipx::current_core]


#########################################################################
# step 3: set AXI lite registers
#   current implementation contains two registers: CTRL (control) and MXROW (max row)

# add RTL kernel registers
ipx::add_register CTRL [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]
ipx::add_register MXROW [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]
ipx::add_register CYCLES_LSB [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]
ipx::add_register CYCLES_MSB [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]

# set RTL kernel register property (CTRL)
set_property description {Control Signals} [ipx::get_registers CTRL -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]
set_property address_offset {0x000} [ipx::get_registers CTRL -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]
set_property size {32} [ipx::get_registers CTRL -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]

# set RTL kernel register property (MXROW)
# MXROW address is set to 0x100 to avoid (possible) conflict with reserved addresses
# (see https://docs.xilinx.com/r/en-US/ug1399-vitis-hls/S_AXILITE-Control-Register-Map)
set_property description {Number of Rows of Matrix A} [ipx::get_registers MXROW -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]
set_property address_offset {0x100} [ipx::get_registers MXROW -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]
set_property size {32} [ipx::get_registers MXROW -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]

# set RTL kernel register property (CYCLES_LSB)
# CYCLES_LSB address is set to 0x104 to avoid (possible) conflict with reserved addresses
set_property description {Number of Execution Cycles LSB side} [ipx::get_registers CYCLES_LSB -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]
set_property address_offset {0x104} [ipx::get_registers CYCLES_LSB -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]
set_property size {32} [ipx::get_registers CYCLES_LSB -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]

# set RTL kernel register property (CYCLES_MSB)
# CYCLES_MSB address is set to 0x108 to avoid (possible) conflict with reserved addresses
set_property description {Number of Execution Cycles MSB side} [ipx::get_registers CYCLES_MSB -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]
set_property address_offset {0x108} [ipx::get_registers CYCLES_MSB -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]
set_property size {32} [ipx::get_registers CYCLES_MSB -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]


#########################################################################
# step 4: package vivado IP and generate vitis kernel file

# set required properties for vitis kernel
set_property sdx_kernel true [ipx::current_core]
set_property sdx_kernel_type rtl [ipx::current_core]

# packaging vivado IP
ipx::update_source_project_archive -component [ipx::current_core]
ipx::save_core [ipx::current_core]

# generate vitis kernel from vivado IP
package_xo -force -xo_path ../krnl_main.xo -kernel_name krnl_main -ctrl_protocol ap_ctrl_hs -ip_directory ./krnl_main_ip -output_kernel_xml ../krnl_main.xml
