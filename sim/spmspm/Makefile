CC = g++
CFLAGS = -std=c++17 -W -Wall -g -O2

TARGET = main
OBJDIR = obj

SRCS = main.cc config.cc spmspm_config.cc cas.cc clk_cycle.cc data_type.cc merge_fifo.cc merge_network.cc merge_node.cc merge_tree.cc input_controller_a.cc sram.cc
DEPS = config.h spmspm_config.h cas.h clk_cycle.h data_type.h merge_fifo.h merge_network.h merge_node.h merge_tree.h fifo.h input_controller_a.h sram.h
OBJS = $(SRCS:%.cc=$(OBJDIR)/%.o)

.PHONY: all clean

all: $(OBJS)
	$(CC) -o $(TARGET) $^

$(OBJDIR)/%.o: %.cc $(DEPS) | $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ $<

$(OBJDIR):
	mkdir -p $(OBJDIR)

$(DATADIR):
	mkdir -p $(DATADIR)

run:
	./$(TARGET) params

clean:
	rm -rf $(OBJDIR)
	rm -f ${TARGET}
