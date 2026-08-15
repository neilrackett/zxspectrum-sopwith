#
# Copyright (C) 2026 Neil Rackett
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Makefile for ZX Sopwith
#
# Build inside the toolkit container:
#
#   zxcmd make
#
# See https://github.com/neilrackett/zxspectrum-toolkit-docker

CC := zcc

SRC_DIR := src
BUILD_DIR := dist
TOOLS_DIR := tools

TARGET := sopwith

SRCS := \
	$(SRC_DIR)/main.c \
	$(SRC_DIR)/game.c \
	$(SRC_DIR)/objects.c \
	$(SRC_DIR)/auto.c \
	$(SRC_DIR)/collide.c \
	$(SRC_DIR)/render.c \
	$(SRC_DIR)/level.c \
	$(SRC_DIR)/sprites.c \
	$(SRC_DIR)/sound.c \
	$(SRC_DIR)/keys.c \
	$(SRC_DIR)/gfx.asm \
	$(SRC_DIR)/keys.asm \
	$(SRC_DIR)/sound.asm

# Generated: sprite frames, and the ground profile compressed
GEN := $(BUILD_DIR)/sprites.h $(BUILD_DIR)/ground_zx0.h

# The code loads at $5CD0, the lowest address there is: BASIC's program area
# starts at 23755 and appmake puts the binary five bytes in, inside a REM on
# line 1, so that the tape needs no CLEAR and wastes nothing below it. Change
# this and the tape loader's jump no longer lands on the first instruction.
#
# The back buffer is nailed to the last six kilobytes by gfx.asm, so
# everything the linker places - code, constants and variables alike - has to
# fit below it. That is most of why the object pool is a fixed array and the
# sprites are packed to a bit a pixel. The stack goes just under the buffer,
# there being no memory above it.
ORG := 23760

# Where the stack starts, just below the back buffer that gfx.asm nails to the
# top of memory. checkfit.py is given both and fails the build if the
# variables have grown up into either.
#
# The snapshot needs the same address, for a different reason. Left to itself
# appmake puts the .sna's stack a few hundred bytes above the load address -
# inside the code - and the startup pushes IY and HL before it relocates the
# stack, so four bytes of the arithmetic library are gone before the game
# starts and it resets the first time it multiplies. --sna-sp is meant to
# control that and does not, so snafix.py rewrites the header afterwards. The
# tape build never suffered, because BASIC leaves the stack high.
# $E7F0, as a decimal because appmake wants one
STACK := 59376

# zsdcc rather than sccz80: slower to compile, markedly better code, which
# tells on a game moving fifty objects and drawing forty sprites ten times a
# second. -m writes a .map alongside the binary for z88dk-dis and -ticks.
#
# The game never calls printf or malloc, and saying so drops the terminal
# driver, the file descriptor table and both heaps: about three kilobytes
# that would otherwise be linked in on the strength of the default startup.
#
# sdcc_iy rather than sdcc_ix. The two differ in which index register the
# compiler keeps its frame pointer in, and sdcc_ix is the one to reach for
# when the ROM's interrupt handler has to run, since that needs IY held at
# $5C3A throughout. It does not help: the linked binary is full of writes to
# IY either way. The game runs with interrupts off instead, which makes the
# question moot and sdcc_iy 525 bytes smaller.
CFLAGS := +zx -vn -SO3 -clib=sdcc_iy -m -startup=31 --opt-code-size \
	--max-allocs-per-node200000 \
	-pragma-define:CRT_ENABLE_STDIO=0 \
	-pragma-define:CLIB_MALLOC_HEAP_SIZE=0 \
	-pragma-define:CLIB_STDIO_HEAP_SIZE=0 \
	-pragma-define:CRT_ENABLE_CLOSE=0 \
	-pragma-define:REGISTER_SP=$(STACK) \
	-zorg=$(ORG) -I$(BUILD_DIR) -I$(SRC_DIR)

.NOTPARALLEL:

all: tap z80

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

## Sprite frames: every rotation the game asks for, packed to a bit a pixel
$(BUILD_DIR)/sprites.h: $(SRC_DIR)/sprites.txt $(TOOLS_DIR)/mksprites.py | $(BUILD_DIR)
	@echo "Generating sprite frames..."
	python3 $(TOOLS_DIR)/mksprites.py $(SRC_DIR)/sprites.txt $@

## Ground profile: three thousand heights, compressed to a fraction of that
$(BUILD_DIR)/ground_zx0.h: $(SRC_DIR)/ground.txt $(TOOLS_DIR)/mkground.py | $(BUILD_DIR)
	@echo "Compressing the ground profile..."
	python3 $(TOOLS_DIR)/mkground.py $(SRC_DIR)/ground.txt $(BUILD_DIR)/ground.bin
	z88dk-zx0 -f $(BUILD_DIR)/ground.bin $(BUILD_DIR)/ground.zx0
	python3 $(TOOLS_DIR)/bin2c.py $(BUILD_DIR)/ground.zx0 $@ ground_zx0

## Tape image, for real hardware
tap: $(GEN) | $(BUILD_DIR)
	@echo "Building $(TARGET).tap..."
	$(CC) $(CFLAGS) $(SRCS) -o $(BUILD_DIR)/$(TARGET) -create-app
	@python3 $(TOOLS_DIR)/checkfit.py $(BUILD_DIR)/$(TARGET).map \
		$(SRC_DIR)/gfx.asm $(STACK)

## Snapshot, the intermediate for the .z80
sna: $(GEN) | $(BUILD_DIR)
	@echo "Building $(TARGET).sna..."
	$(CC) $(CFLAGS) $(SRCS) -o $(BUILD_DIR)/$(TARGET) -create-app -Cz"--sna"
	@python3 $(TOOLS_DIR)/checkfit.py $(BUILD_DIR)/$(TARGET).map \
		$(SRC_DIR)/gfx.asm $(STACK)
	@python3 $(TOOLS_DIR)/snafix.py $(BUILD_DIR)/$(TARGET).sna \
		$(BUILD_DIR)/$(TARGET)_CODE.bin $(ORG) $(STACK)

## Snapshot in .z80 form, via snapconv from fuse-emulator-utils
z80: sna
	@echo "Converting $(TARGET).sna to $(TARGET).z80..."
	snapconv $(BUILD_DIR)/$(TARGET).sna $(BUILD_DIR)/$(TARGET).z80

## Where the memory went
size: tap
	@python3 $(TOOLS_DIR)/checkfit.py $(BUILD_DIR)/$(TARGET).map \
		$(SRC_DIR)/gfx.asm $(STACK)

## Cycle counts, for deciding what to move into assembly next
profile: tap
	z88dk-ticks $(BUILD_DIR)/$(TARGET).tap -counter 20000000 || true

clean:
	@echo "Cleaning..."
	rm -rf $(BUILD_DIR)

.PHONY: all tap sna z80 size profile clean
