#########################################################################
set IP_DIR "vivado_ip"


#########################################################################
# step 1: create vivado project and add source files

# create ip project with part name in command line argvs
create_project krnl_mt ./krnl_mt -part [lindex $argv 0]

# RTL code
add_files -norecurse {
    ../axis_interface.sv
    ../cas.v
    ../fifo_set.v
    ../krnl_mt_axil_slave.sv
    ../krnl_mt.sv
    ../merge_fifo_set.v
    ../merge_network.v
    ../merge_node.v
    ../merge_tree.v
    ../merge_tree_wrapper.sv
    ../mux_2to1.v
    ../sync_fifo.v
}

# IPs
add_files -norecurse ../${IP_DIR}/clk_wiz_0/clk_wiz_0.xci
add_files -norecurse ../${IP_DIR}/axil_clk_converter/axil_clk_converter.xci
add_files -norecurse ../${IP_DIR}/axis_clk_converter_slv/axis_clk_converter_slv.xci
add_files -norecurse ../${IP_DIR}/axis_clk_converter_mst/axis_clk_converter_mst.xci

# constraints
add_files -norecurse ../krnl_mt.xdc

update_compile_order -fileset sources_1

# create IP packaging project
ipx::package_project -root_dir ./krnl_mt_ip -vendor xilinx.com -library user -taxonomy /UserIP -import_files -set_current true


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
ipx::associate_bus_interfaces -busif axil_slv  -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_slv0 -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_slv1 -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_slv2 -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_slv3 -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_slv4 -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_slv5 -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_slv6 -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_slv7 -clock ap_clk [ipx::current_core]
ipx::associate_bus_interfaces -busif axis_mst0 -clock ap_clk [ipx::current_core]


#########################################################################
# step 3: set AXI lite registers
#   current implementation contains only CTRL register

# add RTL kernel registers
ipx::add_register CTRL [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]

# set RTL kernel registers property
set_property description {Control Signals} [ipx::get_registers CTRL -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]
set_property address_offset {0x000} [ipx::get_registers CTRL -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]
set_property size {32} [ipx::get_registers CTRL -of_objects [ipx::get_address_blocks reg0 -of_objects [ipx::get_memory_maps axil_slv -of_objects [ipx::current_core]]]]


#########################################################################
# step 4: package vivado IP and generate vitis kernel file

# set required property for vitis kernel
set_property sdx_kernel true [ipx::current_core]
set_property sdx_kernel_type rtl [ipx::current_core]

# packaging vivado IP
ipx::update_source_project_archive -component [ipx::current_core]
ipx::save_core [ipx::current_core]

# generate vitis kernel from vivado IP
package_xo -force -xo_path ../krnl_mt.xo -kernel_name krnl_mt -ctrl_protocol ap_ctrl_hs -ip_directory ./krnl_mt_ip -output_kernel_xml ../krnl_mt.xml
