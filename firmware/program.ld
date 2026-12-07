OUTPUT_ARCH(riscv)
ENTRY(_start)
MEMORY { RAM (rwx) : ORIGIN = 0x80000000, LENGTH = 8M }
SECTIONS {
 .text : { *(.text.init) *(.text*) } > RAM
 .rodata : { *(.rodata*) *(.srodata*) } > RAM
 .data : { *(.data*) *(.sdata*) } > RAM
 . = ALIGN(16);
 __bss_start = .;
 .bss (NOLOAD) : { *(.bss*) *(.sbss*) *(COMMON) } > RAM
 __bss_end = .;
 __stack_top = ORIGIN(RAM)+LENGTH(RAM);
}
