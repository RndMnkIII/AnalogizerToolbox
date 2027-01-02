# Programa de Toolbox 2. Ubuntu: apt install gcc-riscv64-unknown-elf
CROSS ?= riscv64-unknown-elf-
CFLAGS = -march=rv32im -mabi=ilp32 -Os -std=c11 -ffreestanding -fno-tree-loop-distribute-patterns -fno-pic \
         -ffunction-sections -fdata-sections -Wall -Wextra -Werror
OBJ = start.o main.o sound.o lib.o
DATA = ../src/fpga/core/soc/data

all: build.bin
	python3 ../tools/bin2lanes.py build.bin $(DATA)/fw
	$(CROSS)size build.elf
%.o: %.c hw.h sound.h samples.h glyphs.h cores.h
	$(CROSS)gcc $(CFLAGS) -c $< -o $@
%.o: %.S
	$(CROSS)gcc -march=rv32im -mabi=ilp32 -c $< -o $@
build.elf: $(OBJ) link.ld
	$(CROSS)gcc -march=rv32im -mabi=ilp32 -nostdlib -Wl,--gc-sections,--no-warn-rwx-segments -T link.ld $(OBJ) -lgcc -o $@
build.bin: build.elf
	$(CROSS)objcopy -O binary $< $@
clean:
	rm -f *.o build.elf build.bin
