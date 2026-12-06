// Minimal bare metal entry for the cache benchmarks.
// Sets the stack, calls main, then halts on ebreak so the testbench sees trap.
    .section .text.init
    .globl _start
_start:
    lui   sp, %hi(__stack_top)
    addi  sp, sp, %lo(__stack_top)
    jal   ra, main
halt:
    ebreak
    j     halt
