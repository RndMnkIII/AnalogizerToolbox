/* 128 KB de RAM: programa y constantes, datos, y la pila creciendo desde el final */
MEMORY { ram (rwx) : ORIGIN = 0, LENGTH = 128K }
SECTIONS {
  .text : { KEEP(*(.init)) *(.text*) *(.rodata* .srodata*) . = ALIGN(4); _ctors = .; _ctors_end = .; } > ram
  .data : { *(.data*) __global_pointer$ = . + 0x400; *(.sdata*) . = ALIGN(4); } > ram
  .bss (NOLOAD) : { . = ALIGN(4); _sbss = .; *(.sbss*) *(.bss*) *(COMMON) . = ALIGN(4); _ebss = .; } > ram
  _stack = ORIGIN(ram) + LENGTH(ram);
  ASSERT(_ebss + 1024 <= _stack, "quedan menos de 1 KB para la pila")
}
