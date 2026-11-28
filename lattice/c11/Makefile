# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# Bott-Galois C11 kernels: gcc only, no new framework.

CC = /usr/bin/gcc
CFLAGS = -std=c11 -O2 -Wall -Wextra
TARGET = bench
SRCS = bott_galois.c bench.c
OBJS = bott_galois.o bench.o

all: $(TARGET)

$(TARGET): $(OBJS)
	$(CC) $(CFLAGS) -o $@ $(OBJS)

bott_galois.o: bott_galois.c bott_galois.h
	$(CC) $(CFLAGS) -c bott_galois.c

bench.o: bench.c bott_galois.h
	$(CC) $(CFLAGS) -c bench.c

test: all
	./$(TARGET)

clean:
	rm -f $(TARGET) $(OBJS)

.PHONY: all test clean
