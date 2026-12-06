/* Program at address 0. The BRAM model is 1 MB and the array region at
   0x00020000 is filled at runtime, so nothing large lands in the image. */
__stack_top = 0x000F0000;

SECTIONS {
    . = 0x00000000;
    .text : { *(.text.init) *(.text*) }
    .rodata : { *(.rodata*) }
    .data : { *(.data*) }
    .bss : { *(.bss*) *(COMMON) }
    _end = .;
}
