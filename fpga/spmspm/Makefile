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


##### FPGA implementation
VIVADO_BIN := /tools/Xilinx/Vivado/2022.2/bin/vivado

# IP_DIR must be the same as in gen_ip.tcl and packe_kernel.tcl
IP_DIR := vivado_ip
KRNL_DIR := vivado_krnl

PART := xcu55c-fsvh2892-2L-e
PLATFORM := xilinx_u55c_gen3x16_xdma_3_202210_1

gen_ip:
	rm -rf $(IP_DIR); mkdir $(IP_DIR); $(VIVADO_BIN) -log ./$(IP_DIR)/vivado.log -journal ./$(IP_DIR)/vivado.jou -mode batch -source ./gen_ip.tcl -tclargs $(PART)

pack_kernel:
	rm -rf $(KRNL_DIR); mkdir $(KRNL_DIR); cd $(KRNL_DIR); $(VIVADO_BIN) -log ./vivado.log -journal ./vivado.jou -mode batch -source ../pack_kernel.tcl -tclargs $(PART)
