VERILOG_ANALYSIS = vlogan -full64 -v2005
ELABORATION      = vcs -full64
TARGET           = simv
SRCS             = simsrc
TOP_MODULE       = Main

.PHONY: all run wave clean

all:
	$(VERILOG_ANALYSIS) -f $(SRCS)
	$(ELABORATION) -o $(TARGET) $(TOP_MODULE)

run:
	./${TARGET}

wave:
	$(VERILOG_ANALYSIS) +define+GENERATE_WAVEFORM -f $(SRCS)
	$(ELABORATION) -o $(TARGET) $(TOP_MODULE)

clean:
	rm -rf $(TARGET) $(TARGET).daidir csrc ucli.key AN.DB
