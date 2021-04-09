CC = g++
CFLAGS = -std=c++11 -W -Wall -g -O2

TARGET = main
OBJDIR = obj
DATADIR = data

SRCS = main.cc data_generator.cc
DEPS = data_generator.h
OBJS = $(SRCS:%.cc=$(OBJDIR)/%.o)

.PHONY: all clean

all: $(OBJS)
	$(CC) -o $(TARGET) $^

$(OBJDIR)/%.o: %.cc $(DEPS) | $(OBJDIR) $(DATADIR)
	$(CC) $(CFLAGS) -c -o $@ $<

$(OBJDIR):
	mkdir -p $(OBJDIR)

$(DATADIR):
	mkdir -p $(DATADIR)

clean:
	rm -rf $(OBJDIR)
	rm -f ${TARGET}
