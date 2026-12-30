# Makefile
# See https://docs.cocotb.org/en/stable/quickstart.html for more info

# defaults
SIM ?= icarus
FST ?= -fst # Use more efficient FST format
TOPLEVEL_LANG ?= verilog # This should also cover SV
SRC_DIR = $(CURDIR)/../src
PROJECT_SOURCES = tt_um_ic_icarus_protocol_emulator.sv top.sv cpu/memory/instr_loader.sv cpu/cpu.sv cpu/decode/decode.sv cpu/decode/dpdecode.sv cpu/decode/register_file.sv cpu/execute/alu.sv cpu/execute/cond.sv cpu/execute/controldecode.sv cpu/execute/execute.sv cpu/execute/next.sv cpu/fetch/fetch.sv cpu/hazard/forward.sv cpu/hazard/hazard.sv cpu/memory/codemem.sv cpu/memory/datamem.sv pio/clkdiv.sv pio/fifo.sv pio/imem.sv pio/pins.sv pio/pio.sv pio/reg_interface.sv pio/sequencer.sv pio/shift_reg.sv

ifneq ($(GATES),yes)

# RTL simulation:
SIM_BUILD				= sim_build/rtl
VERILOG_SOURCES += $(addprefix $(SRC_DIR)/,$(PROJECT_SOURCES))

ifeq ($(SIM_SRAM_MACRO),yes)
SRAM_MODEL_DIR ?= $(PDK_ROOT)/ihp-sg13cmos5l/libs.ref/sg13cmos5l_sram/verilog
SRAM_MODELS = $(addprefix $(SRAM_MODEL_DIR)/,RM_IHPSG13_1P_core_behavioral_bm_bist.v RM_IHPSG13_1P_256x16_c2_bm_bist.v)
ifneq ($(words $(wildcard $(SRAM_MODELS))),2)
$(error SRAM models missing from $(SRAM_MODEL_DIR). Set PDK_ROOT or SRAM_MODEL_DIR)
endif
SIM_BUILD = sim_build/rtl_sram
COMPILE_ARGS += -DSIM_SRAM_MACRO -DFUNCTIONAL
VERILOG_SOURCES += $(SRAM_MODELS)
endif

else

# Gate level simulation:
SIM_BUILD				= sim_build/gl
COMPILE_ARGS    += -DGL_TEST
COMPILE_ARGS    += -DFUNCTIONAL
COMPILE_ARGS    += -DSIM
VERILOG_SOURCES += $(PDK_ROOT)/ihp-sg13cmos5l/libs.ref/sg13cmos5l_io/verilog/sg13cmos5l_io.v
VERILOG_SOURCES += $(PDK_ROOT)/ihp-sg13cmos5l/libs.ref/sg13cmos5l_stdcell/verilog/sg13cmos5l_stdcell.v

# this gets copied in by the GDS action workflow
VERILOG_SOURCES += $(CURDIR)/gate_level_netlist.v

endif

# Allow sharing configuration between design and testbench via `include`:
COMPILE_ARGS 		+= -I$(SRC_DIR)

# Include the testbench sources:
TESTBENCH_SOURCE = $(CURDIR)/tb.v
VERILOG_SOURCES += $(TESTBENCH_SOURCE)
COCOTB_TOPLEVEL = tb

# List test modules to run, separated by commas and without the .py suffix:
COCOTB_TEST_MODULES = test

# include cocotb's make rules to take care of the simulator setup
include $(shell cocotb-config --makefiles)/Makefile.sim

.PHONY: test test-all

test: test-all

test-all: sim
ifneq ($(GATES),yes)
	@"$(PYTHON_BIN)" run_component_tests.py "$(MAKE)" "$(SRC_DIR)" $(PROJECT_SOURCES)
endif
