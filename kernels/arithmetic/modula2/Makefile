# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# kernels/arithmetic/modula2/Makefile -- native Modula-2 CRT backend.
#
# Builds the Modula-2 CRT verification backend with GNU Modula-2
# (gm2 13.3.0, ISO dialect) and runs it. The backend reuses the
# existing m2lib (NatArith, NumberTheory, ModArith) for all
# primitive arithmetic; only the CRT-specific modules are built
# here. Fail-closed: a missing compiler, a failed compilation, a
# failed arithmetic check, or a certificate disagreement exits
# non-zero and is never reported as PASS.
#
# Targets:
#   all     build CRTVerify and CRTTests
#   verify  build, run CRTVerify + CRTTests, run the Janet
#           differential check (crt-m2-diff.janet), print the
#           full acceptance report. Exits non-zero on any failure.
#   test    build and run CRTTests only
#   clean   remove build artifacts

GM2 ?= gm2
M2LIB = ../../../m2-workstation/lean-m2/m2lib/src
FLAGS = -fiso -g -O1 -I$(M2LIB) -I.
BUILD = build
# Janet is not on PATH; the repo pins it (verify.sh uses the same
# default). Override with JANET=/path/to/janet.
JANET ?= $(HOME)/workspace/.tools/janet-src/build/janet

M2LIB_MODS = NatArith NumberTheory ModArith
LOCAL_MODS = ExactInteger ModularArithmetic CRT CRTCertificate CRTIdempotents CRToperators
PROGRAMS = CRTVerify CRTTests CRTIdempotentVerify

OBJS = $(addprefix $(BUILD)/,$(addsuffix .o,$(M2LIB_MODS) $(LOCAL_MODS)))

vpath %.mod $(M2LIB) .

all: $(BUILD)/CRTVerify $(BUILD)/CRTTests $(BUILD)/CRTIdempotentVerify

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/%.o: %.mod | $(BUILD)
	$(GM2) $(FLAGS) -c $< -o $@

$(BUILD)/CRTVerify: CRTVerify.mod $(OBJS)
	$(GM2) $(FLAGS) CRTVerify.mod $(OBJS) -o $@

$(BUILD)/CRTTests: CRTTests.mod $(OBJS)
	$(GM2) $(FLAGS) CRTTests.mod $(OBJS) -o $@

$(BUILD)/CRTIdempotentVerify: CRTIdempotentVerify.mod $(OBJS)
	$(GM2) $(FLAGS) CRTIdempotentVerify.mod $(OBJS) -o $@

verify: all
	./$(BUILD)/CRTVerify > $(BUILD)/crtverify.out || (cat $(BUILD)/crtverify.out; exit 1)
	cat $(BUILD)/crtverify.out
	./$(BUILD)/CRTIdempotentVerify > $(BUILD)/crtidempotent.out || (cat $(BUILD)/crtidempotent.out; exit 1)
	cat $(BUILD)/crtidempotent.out
	./$(BUILD)/CRTTests > $(BUILD)/crttests.out || (cat $(BUILD)/crttests.out; exit 1)
	cat $(BUILD)/crttests.out
	$(JANET) crt-m2-diff.janet

test: $(BUILD)/CRTTests
	./$(BUILD)/CRTTests

clean:
	rm -rf $(BUILD)

.PHONY: all verify test clean
