OUTPUT_ARCH(riscv)
ENTRY(_start)
SECTIONS {
 . = 0x00400000;
 .text : { *(.text.init) *(.text*) }
 /DISCARD/ : { *(.comment) *(.riscv.attributes) }
 ASSERT(SIZEOF(.text) <= 32768, "Boot ROM overflow")
}
