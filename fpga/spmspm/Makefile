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

.PHONY: sim_mt all run clean gen_ip_mt pack_kernel_mt build_hw_mt strm_issue.xo strm_dump.xo xclbin_mt build_sw_mt host_krnl_mt_hw host_krnl_mt_hw_emu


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

VERILOG_SRCS_SIM_MT = sim/krnl_mt_sim.sv sim/merge_tree_sim.v axis_interface.sv cas.v fifo_set.v krnl_mt.sv krnl_mt_axil_slave.sv merge_fifo_set.v merge_network.v merge_node.v merge_tree.v merge_tree_wrapper.sv mux_2to1.v sync_fifo.v

# TOP_MODULE_SIM_MT = MergeTreeSim
TOP_MODULE_SIM_MT = KrnlMTSim

sim_mt:
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_GLBL)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIL_CLK_CONVERTER)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIL_VIP_MST) $(VIVADO_IP_MT_AXIL_VIP_MST_PKG)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIS_CLK_CONVERTER_MST)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIS_CLK_CONVERTER_SLV)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIS_VIP_MST) $(VIVADO_IP_MT_AXIS_VIP_MST_PKG)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_AXIS_VIP_SLV) $(VIVADO_IP_MT_AXIS_VIP_SLV_PKG)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VIVADO_IP_MT_CLK_WIZ_0_0) $(VIVADO_IP_MT_CLK_WIZ_0_1)
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VERILOG_SRCS_SIM_MT)
	$(ELABORATION) -o $(SIM_TARGET) -top $(TOP_MODULE_SIM_MT) -top $(TOP_GLBL)


### all

VERILOG_SRCS = sim/main_sim.v accumulator.v cache.v cas.v data_serializer.v fifo_set.v index_val_distributor.v lw_merge_node.v lw_merge_tree.v main.v matrix_a_loader.v matrix_b_loader.v memory.v merge_fifo_set.v merge_network.v merge_node.v merge_tree.v multiplier.v mux_2to1.v pmcu.v pmcu_merge.v pmcu_mul.v pointer_index_converter.v round_robin_arbiter.v sync_fifo.v

TOP_MODULE = MainSim

all:
	$(VERILOG_ANALYSIS) $(TIMESCALE) -sverilog $(VERILOG_SRCS)
	$(ELABORATION) -o $(SIM_TARGET) -top $(TOP_MODULE)

run:
	./${SIM_TARGET}



##### FPGA implementation

VIVADO_BIN := /tools/Xilinx/Vivado/2022.2/bin/vivado

# IP_DIR must be the same as in gen_ip.tcl and packe_kernel.tcl
IP_DIR := vivado_ip
KRNL_DIR := vivado_krnl

# alveo device
# u55c
PART := xcu55c-fsvh2892-2L-e
PLATFORM := xilinx_u55c_gen3x16_xdma_3_202210_1
# u50 (ACRi room)
# PART := xcu50-fsvh2104-2-e
# PLATFORM := xilinx_u50_gen3x16_xdma_201920_3

# TARGET can be hw or hw_emu
# ref: https://docs.xilinx.com/r/en-US/ug1393-vitis-application-acceleration/System-Hardware-Target
TARGET := hw_emu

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


### all



##### host program

XILINX_XRT := /opt/xilinx/xrt
CXXFLAGS := -std=c++17 -Wno-deprecated-declarations
CXXFLAGS += -I$(XILINX_XRT)/include
LDFLAGS := -L$(XILINX_XRT)/lib
LDFLAGS += -lxrt_coreutil


### merge tree only

EXECUTABLE_MT:= host_krnl_mt

HOST_SRCS_MT := ./host/host_krnl_mt.cpp

build_sw_mt: $(EXECUTABLE_MT)_$(TARGET)

$(EXECUTABLE_MT)_$(TARGET): $(HOST_SRCS_MT)
	$(CXX) -o $(EXECUTABLE_MT) $^ $(CXXFLAGS) $(LDFLAGS)


### all



###### clean up

clean:
	rm -rf $(SIM_TARGET) $(SIM_TARGET).daidir csrc ucli.key AN.DB 64 vc_hdrs.h
	rm -rf *.xo*
	rm -rf *.log
	rm -rf *.xclbin*
	rm -rf vivado_ip vivado_krnl _x .Xil .run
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
