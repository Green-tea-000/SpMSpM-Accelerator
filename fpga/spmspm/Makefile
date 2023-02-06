##### simulation
VERILOG_ANALYSIS = vlogan -full64 -v2005 +define+LOG_TO_FILE
ELABORATION      = vcs -full64
TARGET           = simv

VERILOG_SRCS    = sim/merge_tree_sim.v cas.v merge_fifo_set.v merge_network.v merge_node.v merge_tree.v mux_2to1.v sync_fifo.v

TIMESCALE        = -timescale=1ps/1ps # same as in $(VIVADO_HOME)/data/verilog/src/glbl.v

TOP_MODULE       = MergeTreeSim

.PHONY: all run clean

all:
	$(VERILOG_ANALYSIS) $(TIMESCALE) $(VERILOG_SRCS)
	$(ELABORATION) -o $(TARGET) $(TOP_MODULE)

run:
	./${TARGET}

clean:
	rm -rf $(TARGET) $(TARGET).daidir csrc ucli.key AN.DB 64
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

gen_ip:
	rm -rf $(IP_DIR); mkdir $(IP_DIR); $(VIVADO_BIN) -log ./$(IP_DIR)/vivado.log -journal ./$(IP_DIR)/vivado.jou -mode batch -source ./gen_ip.tcl -tclargs $(PART)

pack_kernel:
	rm -rf $(KRNL_DIR); mkdir $(KRNL_DIR); cd $(KRNL_DIR); $(VIVADO_BIN) -log ./vivado.log -journal ./vivado.jou -mode batch -source ../pack_kernel.tcl -tclargs $(PART)

build_hw: strm_issue.xo strm_dump.xo
	v++ $(XOCCLFLAGS) $(XOCCFLAGS) --config krnl_mt.cfg -o krnl_mt_$(TARGET).xclbin krnl_mt.xo strm_issue.xo strm_dump.xo

strm_issue.xo: ./io_interface/strm_issue.cpp
	v++ $(XOCCFLAGS) --kernel strm_issue -c -o $@ $<

strm_dump.xo: ./io_interface/strm_dump.cpp
	v++ $(XOCCFLAGS) --kernel strm_dump -c -o $@ $<

xclbin: gen_ip pack_kernel build_hw


##### host program
XILINX_XRT := /opt/xilinx/xrt
CXXFLAGS := -std=c++17 -Wno-deprecated-declarations
CXXFLAGS += -I$(XILINX_XRT)/include
LDFLAGS := -L$(XILINX_XRT)/lib
LDFLAGS += -lxrt_coreutil

EXECUTABLE:= host_krnl_mt

HOST_SRCS := ./host/host_krnl_mt.cpp

build_sw: $(EXECUTABLE)_$(TARGET)

$(EXECUTABLE)_$(TARGET): $(HOST_SRCS)
	$(CXX) -o $(EXECUTABLE) $^ $(CXXFLAGS) $(LDFLAGS)
