PYTHON ?= python3
IVERILOG ?= iverilog
VVP ?= vvp
YOSYS ?= yosys
OPENLANE ?= python3 -m openlane --dockerized
ARCHS := baseline optimized
BENCH := general32 symmetric32 symmetric32_d4
.PHONY: all model sim bench synth physical clean
all: model sim bench
model:
	$(PYTHON) verification/generate_vectors.py
	$(PYTHON) verification/test_model.py
	$(PYTHON) model/demo.py
build results:
	mkdir -p $@
build/%: rtl/dsp_core.v rtl/dsp_%.v tb/tb_dsp.v | build
	$(IVERILOG) -g2012 -Wall -s tb_dsp -DDUT=dsp_$* -o $@ $^
sim: model $(addprefix build/,$(ARCHS)) | results
	@set -eu; for a in $(ARCHS); do \
		$(VVP) build/$$a +VECTORS=verification/functional.txt > results/rtl_$$a.log; \
		cat results/rtl_$$a.log; grep -q '^PASS' results/rtl_$$a.log; done
bench: model $(addprefix build/,$(ARCHS)) | results
	@set -eu; for a in $(ARCHS); do for b in $(BENCH); do \
		$(VVP) build/$$a +VECTORS=verification/$$b.txt +VCD=results/$${a}_$$b.vcd > results/rtl_$${a}_$$b.log; \
		cat results/rtl_$${a}_$$b.log; grep -q '^PASS' results/rtl_$${a}_$$b.log; done; done
synth: | results
	@set -eu; for a in $(ARCHS); do \
		$(YOSYS) -p "read_verilog rtl/dsp_core.v rtl/dsp_$$a.v; hierarchy -check -top dsp_$$a; synth -top dsp_$$a; check -assert; stat" > results/yosys_$$a.log; \
		tail -30 results/yosys_$$a.log; done
physical:
	$(OPENLANE) --pdk sky130A physical/baseline/config.json
	$(OPENLANE) --pdk sky130A physical/optimized/config.json
clean:
	rm -rf build
