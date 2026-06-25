# cocotb + Verilator testbench for rtl/fifo.sv
#
# Usage:
#   make            # run the tests
#   make WAVES=1    # run and dump a waveform (dump.vcd)
#   make clean      # remove build artifacts

TOPLEVEL_LANG ?= verilog
SIM           ?= verilator

# Use the Python that cocotb is installed under (e.g. the oss-cad-suite python),
# rather than the system "python" that may not have cocotb available.
PYTHON_BIN ?= $(shell cocotb-config --python-bin)

PWD       := $(shell pwd)
RTL_DIR   := $(PWD)/../../rtl
MODEL_DIR := $(PWD)/../models

# DUT + behavioral replacement for the Xilinx BRAM IP
VERILOG_SOURCES  = $(RTL_DIR)/fifo.sv
VERILOG_SOURCES += $(MODEL_DIR)/fifo_mem_model.sv

# Top-level RTL module and Python test module (test_fifo.py)
TOPLEVEL = fifo
MODULE   = test_fifo

# Verilator: suppress benign width/comb warnings present in the RTL
EXTRA_ARGS += -Wno-WIDTHEXPAND
EXTRA_ARGS += -Wno-WIDTHTRUNC
EXTRA_ARGS += -Wno-UNOPTFLAT

include $(shell cocotb-config --makefiles)/Makefile.sim
