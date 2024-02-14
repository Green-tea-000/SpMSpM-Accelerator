.PHONY: sim

all: sim

run:
	./${SIM_TARGET}


##### simulation (synopsys vcs)

VHDL_ANALYSIS    = vhdlan -full64 -vhdl08
VERILOG_ANALYSIS = vlogan -full64 -v2005
ELABORATION      = vcs -full64
SIM_TARGET       = simv

VIVADO_HOME      = /tools/Xilinx/Vivado/2022.2
VIVADO_GLBL      = $(VIVADO_HOME)/data/verilog/src/glbl.v
VIVADO_IP_DIR    = vivado_ip

TIMESCALE = -timescale=1ns/1ps

TOP_GLBL = glbl # defined in VIVADO_GLBL


### merge tree only

VIVADO_IP_MT_AXIL_CLK_CONVERTER = ./$(VIVADO_IP_DIR)/axil_clk_converter/sim/axil_clk_converter.v
VIVADO_IP_MT_AXIL_VIP_MST = ./$(VIVADO_IP_DIR)/axil_vip_mst/sim/axil_vip_mst.sv
VIVADO_IP_MT_AXIL_VIP_MST_PKG = ./$(VIVADO_IP_DIR)/axil_vip_mst/sim/axil_vip_mst_pkg.sv
VIVADO_IP_MT_AXIS_CLK_CONVERTER_MST = ./$(VIVADO_IP_DIR)/axis_clk_converter_mst/sim/axis_clk_converter_mst.v
VIVADO_IP_MT_AXIS_CLK_CONVERTER_SLV = ./$(VIVADO_IP_DIR)/axis_clk_converter_slv/sim/axis_clk_converter_slv.v
VIVADO_IP_MT_AXIS_VIP_MST = ./$(VIVADO_IP_DIR)/axis_vip_mst/sim/axis_vip_mst.sv
VIVADO_IP_MT_AXIS_VIP_MST_PKG = ./$(VIVADO_IP_DIR)/axis_vip_mst/sim/axis_vip_mst_pkg.sv
VIVADO_IP_MT_AXIS_VIP_SLV = ./$(VIVADO_IP_DIR)/axis_vip_slv/sim/axis_vip_slv.sv
VIVADO_IP_MT_AXIS_VIP_SLV_PKG = ./$(VIVADO_IP_DIR)/axis_vip_slv/sim/axis_vip_slv_pkg.sv
VIVADO_IP_MT_CLK_WIZ_0_0 = ./$(VIVADO_IP_DIR)/clk_wiz_0/clk_wiz_0.v
VIVADO_IP_MT_CLK_WIZ_0_1 = ./$(VIVADO_IP_DIR)/clk_wiz_0/clk_wiz_0_clk_wiz.v

VERILOG_SRCS_SIM_MT = sim/merge_tree_sim.v cas.v merge_fifo_set.v merge_network.v merge_node.v merge_tree.v mux_2to1.v sync_fifo.v

VERILOG_SRCS_SIM_MT_KRNL = sim/krnl_mt_sim.sv axis_interface.sv cas.v fifo_set.v krnl_mt.sv krnl_mt_axil_slave.sv merge_fifo_set.v merge_network.v merge_node.v merge_tree.v merge_tree_wrapper.sv mux_2to1.v sync_fifo.v

TOP_MODULE_SIM_MT = MergeTreeSim
TOP_MODULE_SIM_MT_KRNL = KrnlMTSim

sim_mt:
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VERILOG_SRCS_SIM_MT)
	$(ELABORATION) -o $(SIM_TARGET) -top $(TOP_MODULE_SIM_MT)

sim_mt_krnl:
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_GLBL)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIL_CLK_CONVERTER)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIL_VIP_MST) $(VIVADO_IP_MT_AXIL_VIP_MST_PKG)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIS_CLK_CONVERTER_MST)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIS_CLK_CONVERTER_SLV)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIS_VIP_MST) $(VIVADO_IP_MT_AXIS_VIP_MST_PKG)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIS_VIP_SLV) $(VIVADO_IP_MT_AXIS_VIP_SLV_PKG)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_CLK_WIZ_0_0) $(VIVADO_IP_MT_CLK_WIZ_0_1)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VERILOG_SRCS_SIM_MT_KRNL)
	$(ELABORATION) -o $(SIM_TARGET) -top $(TOP_MODULE_SIM_MT_KRNL) -top $(TOP_GLBL)


### main

VIVADO_IP_CLK_WIZ_0_0 = ./$(VIVADO_IP_DIR)/clk_wiz_0/clk_wiz_0.v
VIVADO_IP_CLK_WIZ_0_1 = ./$(VIVADO_IP_DIR)/clk_wiz_0/clk_wiz_0_clk_wiz.v
VIVADO_IP_AXIS_CDC_SYNC_MAL_RPTR = ./$(VIVADO_IP_DIR)/axis_cdc_sync_mal_rptr/sim/axis_cdc_sync_mal_rptr.v
VIVADO_IP_AXIS_CDC_SYNC_MAL_CV = ./$(VIVADO_IP_DIR)/axis_cdc_sync_mal_cv/sim/axis_cdc_sync_mal_cv.v
VIVADO_IP_AXIS_CDC_SYNC_MAL_CV_INFO = ./$(VIVADO_IP_DIR)/axis_cdc_sync_mal_cv_info/sim/axis_cdc_sync_mal_cv_info.v
VIVADO_IP_AXIS_CDC_SYNC_MBL_ADDR = ./$(VIVADO_IP_DIR)/axis_cdc_sync_mbl_addr/sim/axis_cdc_sync_mbl_addr.v
VIVADO_IP_AXIS_CDC_SYNC_MBL_DATA = ./$(VIVADO_IP_DIR)/axis_cdc_sync_mbl_data/sim/axis_cdc_sync_mbl_data.v
VIVADO_IP_AXIS_CDC_SYNC_MC_RPTR = ./$(VIVADO_IP_DIR)/axis_cdc_sync_mc_rptr/sim/axis_cdc_sync_mc_rptr.v
VIVADO_IP_AXIS_CDC_SYNC_MC_CV = ./$(VIVADO_IP_DIR)/axis_cdc_sync_mc_cv/sim/axis_cdc_sync_mc_cv.v
VIVADO_IP_AXIL_CDC_SYNC = ./$(VIVADO_IP_DIR)/axil_cdc_sync/sim/axil_cdc_sync.v
VIVADO_IP_MULFP32_1 = ./$(VIVADO_IP_DIR)/mulfp32_1/sim/mulfp32_1.v
VIVADO_IP_ACCFP32_1 = ./$(VIVADO_IP_DIR)/accfp32_1/sim/accfp32_1.v
VIVADO_IP_ADDFP32_0 = ./$(VIVADO_IP_DIR)/addfp32_0/sim/addfp32_0.v
VIVADO_IP_ADDFP32_1 = ./$(VIVADO_IP_DIR)/addfp32_1/sim/addfp32_1.v

VERILOG_SRCS_SIM = postp/adder_layers.v postp/adder_layer.v postp/adder_network_float.v postp/barrel_shift.v postp/coo_adder_float_pipe.v postp/coo_adder_float.v postp/DeRunLength.v postp/float_adder_pipe.v postp/input_manager_post_merge.v postp/output_manager_idval.v postp/output_manager_ptrarr.v postp/post_process_top_als.v postp/sync_fifo_sim.v postp/write_counter.v postp/zero_counter.v postp/zero_eliminator.v sim/main_sim.v sim/main_sim_eval.v accumulator.v async_fifo.v cache.v cas.v data_serializer.v index_val_distributor.v lw_merge_node.v lw_merge_tree.v main.v matrix_a_loader.v matrix_b_loader.v memory.v merge_fifo_set.v merge_network.v merge_node.v merge_tree.v multiplier.v mux_2to1.v pmcu.v pmcu_merge.v pmcu_mul.v pointer_index_converter.v round_robin_arbiter.v sync_fifo.v

VERILOG_SRCS_SIM_KRNL = postp/adder_layers.v postp/adder_layer.v postp/adder_network_float.v postp/barrel_shift.v postp/coo_adder_float_pipe.v postp/coo_adder_float.v postp/DeRunLength.v postp/float_adder_pipe.v postp/input_manager_post_merge.v postp/output_manager_idval.v postp/output_manager_ptrarr.v postp/post_process_top_als.v postp/sync_fifo_sim.v postp/write_counter.v postp/zero_counter.v postp/zero_eliminator.v sim/krnl_main_sim.sv accumulator.v axis_interface.sv cache.v cas.v data_serializer.v index_val_distributor.v krnl_main.sv krnl_main_axil_slave.sv lw_merge_node.v lw_merge_tree.v main.v main_wrapper.sv matrix_a_loader.v matrix_b_loader.v memory.v merge_fifo_set.v merge_network.v merge_node.v merge_tree.v multiplier.v mux_2to1.v pmcu.v pmcu_merge.v pmcu_mul.v pointer_index_converter.v round_robin_arbiter.v sync_fifo.v

# TOP_MODULE_SIM = MainSim
TOP_MODULE_SIM = MainSimEval
TOP_MODULE_SIM_KRNL = KrnlMainSim

sim:
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_GLBL)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MULFP32_1)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_ACCFP32_1)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_ADDFP32_0)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_ADDFP32_1)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VERILOG_SRCS_SIM)
	$(ELABORATION) -o $(SIM_TARGET) -top $(TOP_MODULE_SIM) -top $(TOP_GLBL)

sim_krnl:
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_GLBL)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_CLK_WIZ_0_0) $(VIVADO_IP_CLK_WIZ_0_1)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_AXIS_CDC_SYNC_MAL_RPTR)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_AXIS_CDC_SYNC_MAL_CV)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_AXIS_CDC_SYNC_MAL_CV_INFO)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_AXIS_CDC_SYNC_MBL_ADDR)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_AXIS_CDC_SYNC_MBL_DATA)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_AXIS_CDC_SYNC_MC_RPTR)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_AXIS_CDC_SYNC_MC_CV)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_AXIL_CDC_SYNC)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MULFP32_1)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_ACCFP32_1)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_ADDFP32_0)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_ADDFP32_1)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog +define+RUN_SIM_KRNL+ $(VERILOG_SRCS_SIM_KRNL)
	$(ELABORATION) -o $(SIM_TARGET) -top $(TOP_MODULE_SIM_KRNL) -top $(TOP_GLBL)


##### FPGA implementation

VIVADO_BIN := /tools/Xilinx/Vivado/2022.2/bin/vivado

# IP_DIR must be the same as in gen_ip.tcl and packe_kernel.tcl
IP_DIR := vivado_ip
KRNL_DIR := vivado_krnl

# # alveo u55c
# PART := xcu55c-fsvh2892-2L-e
# PLATFORM := xilinx_u55c_gen3x16_xdma_3_202210_1

# # alveo u50 (ACRi room)
# PART := xcu50-fsvh2104-2-e
# PLATFORM := xilinx_u50_gen3x16_xdma_201920_3

# # zcu104 board (containing the same SoC FPGA as in zcu106 board)
# PART := xczu7ev-ffvc1156-2-e
# PLATFORM := /tools/Xilinx/Vitis/2022.2/base_platforms/xilinx_zcu104_base_202220_1/xilinx_zcu104_base_202220_1.xpfm

# zcu106 board (custom platform created by refering to the URL below)
# https://github.com/Xilinx/Vitis-Tutorials/tree/2022.2/Vitis_Platform_Creation/Design_Tutorials/02-Edge-AI-ZCU104
# see petalinux/petalinux_zcu106.md
# platform/zcu106_vitis_pfm_20222/ was copied from /home/thiem/petalinux/pfm_zcu106/zcu106_vitis_pfm_20222/export/
PART := xczu7ev-ffvc1156-2-e
PLATFORM := platform/zcu106_vitis_pfm_20222/zcu106_vitis_pfm_20222.xpfm

# TARGET can be hw or hw_emu
# ref: https://docs.xilinx.com/r/en-US/ug1393-vitis-application-acceleration/System-Hardware-Target
TARGET := hw

XOCCFLAGS := --platform $(PLATFORM) -t $(TARGET) -s -g
XOCCLFLAGS := --link --optimize 3


### merge tree only

gen_ip_mt:
	rm -rf $(IP_DIR); mkdir $(IP_DIR); $(VIVADO_BIN) -log ./$(IP_DIR)/vivado.log -journal ./$(IP_DIR)/vivado.jou -mode batch -source ./gen_ip_mt.tcl -tclargs $(PART)

pack_kernel_mt:
	rm -rf $(KRNL_DIR); mkdir $(KRNL_DIR); cd $(KRNL_DIR); $(VIVADO_BIN) -log ./vivado.log -journal ./vivado.jou -mode batch -source ../pack_kernel_mt.tcl -tclargs $(PART)

build_hw_mt: strm_issue.xo strm_dump.xo
	v++ $(XOCCLFLAGS) $(XOCCFLAGS) --config krnl_mt.cfg -o krnl_mt_$(TARGET).xclbin krnl_mt.xo strm_issue.xo strm_dump.xo

strm_issue.xo: ./io_interface/strm_issue.cpp
	v++ $(XOCCFLAGS) --kernel strm_issue -c -o $@ $<

strm_dump.xo: ./io_interface/strm_dump.cpp
	v++ $(XOCCFLAGS) --kernel strm_dump -c -o $@ $<

xclbin_mt: gen_ip_mt pack_kernel_mt build_hw_mt


### main

gen_ip:
	rm -rf $(IP_DIR); mkdir $(IP_DIR); $(VIVADO_BIN) -log ./$(IP_DIR)/vivado.log -journal ./$(IP_DIR)/vivado.jou -mode batch -source ./gen_ip.tcl -tclargs $(PART)

pack_kernel:
	rm -rf $(KRNL_DIR); mkdir $(KRNL_DIR); cd $(KRNL_DIR); $(VIVADO_BIN) -log ./vivado.log -journal ./vivado.jou -mode batch -source ../pack_kernel.tcl -tclargs $(PART)

build_hw: matrix_a_rptr.xo matrix_a_cv.xo matrix_b.xo matrix_c_rptr.xo matrix_c_cv.xo
	v++ $(XOCCLFLAGS) $(XOCCFLAGS) --config krnl_main.cfg -o krnl_main_$(TARGET).xclbin krnl_main.xo matrix_a_rptr.xo matrix_a_cv.xo matrix_b.xo matrix_c_rptr.xo matrix_c_cv.xo

matrix_a_rptr.xo: ./io_interface/matrix_a_rptr.cpp
	v++ $(XOCCFLAGS) --kernel matrix_a_rptr -c -o $@ $<

matrix_a_cv.xo: ./io_interface/matrix_a_cv.cpp
	v++ $(XOCCFLAGS) --kernel matrix_a_cv -c -o $@ $<

matrix_b.xo: ./io_interface/matrix_b.cpp
	v++ $(XOCCFLAGS) --hls.pre_tcl ./io_interface/matrix_b.tcl --kernel matrix_b -c -o $@ $<

matrix_c_rptr.xo: ./io_interface/matrix_c_rptr.cpp
	v++ $(XOCCFLAGS) --kernel matrix_c_rptr -c -o $@ $<

matrix_c_cv.xo: ./io_interface/matrix_c_cv.cpp
	v++ $(XOCCFLAGS) --kernel matrix_c_cv -c -o $@ $<

xclbin: gen_ip pack_kernel build_hw


##### host program

XILINX_XRT := /opt/xilinx/xrt
CXXFLAGS := -std=c++17 -Wno-deprecated-declarations
CXXFLAGS += -I$(XILINX_XRT)/include
LDFLAGS := -L$(XILINX_XRT)/lib
LDFLAGS += -lxrt_coreutil


### merge tree only

EXECUTABLE_MT := host_krnl_mt

HOST_SRCS_MT  := ./host/host_krnl_mt.cpp

build_sw_mt: $(EXECUTABLE_MT)_$(TARGET)

$(EXECUTABLE_MT)_$(TARGET): $(HOST_SRCS_MT)
	$(CXX) -o $(EXECUTABLE_MT) $^ $(CXXFLAGS) $(LDFLAGS)


### main

EXECUTABLE  := host_krnl_main

HOST_SRCS   := ./host/host_krnl_main.cpp ./host/util.cpp

build_sw: $(EXECUTABLE)_$(TARGET)

$(EXECUTABLE)_$(TARGET):
	$(CXX) -o $(EXECUTABLE) $(HOST_SRCS) $(CXXFLAGS) $(LDFLAGS)


##### host program (petalinux on zynq)

ZYNQ_CXX := $(CXX)
ZYNQ_CXXFLAGS := -std=c++17 -Wno-deprecated-declarations
ZYNQ_CXXFLAGS += -I/home/thiem/petalinux/sdk_zcu106/sysroots/cortexa72-cortexa53-xilinx-linux/usr/include/xrt
ZYNQ_LDFLAGS := -lxrt_coreutil

ZYNQ_EXECUTABLE  := zynq_host_krnl_main

ZYNQ_HOST_SRCS   := ./host/host_krnl_main.cpp ./host/util.cpp

zynq_build_sw: $(ZYNQ_EXECUTABLE)_$(TARGET)

$(ZYNQ_EXECUTABLE)_$(TARGET):
	$(ZYNQ_CXX) -o $(ZYNQ_EXECUTABLE) $(ZYNQ_HOST_SRCS) $(ZYNQ_CXXFLAGS) $(ZYNQ_LDFLAGS)


###### clean up

clean:
	rm -rf $(SIM_TARGET) $(SIM_TARGET).daidir csrc ucli.key AN.DB 64 vc_hdrs.h
	rm -rf *.xo*
	rm -rf *.log
	rm -rf *.xclbin*
	rm -rf vivado_ip vivado_krnl _x .Xil .run .ipcache
	rm -rf *.xml
	rm -rf *.csv
	rm -rf *.json
	rm -rf *.protoinst
	rm -rf *.wcfg
	rm -rf *.wdb
	rm -rf *.run_summary
	rm -rf *.ltx
	rm -rf xsim.dir
	rm -rf $(EXECUTABLE_MT)
