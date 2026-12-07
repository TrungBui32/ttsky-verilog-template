.option rvc
.option norelax
.section .text.init
.globl _start
_start:
    la t0,handler
    csrw mtvec,t0
    li a3,0x5eed
    la s4,fault
    la s5,bad_high
    la t0,FETCH_TARGET
    c.jr t0
    j fail
resume:
    li t0,0x5eed
    bne a3,t0,fail
    la t0,tohost
    li t1,1
    sw t1,0(t0)
1:  j 1b
.balign 4
handler:
    csrr t0,mcause
    li t1,1
    bne t0,t1,fail
    csrr t0,mepc
    bne t0,s4,fail
    csrr t0,mtval
    bne t0,s5,fail
    la t0,resume
    csrw mepc,t0
    mret
fail:
    la t0,tohost
    li t1,3
    sw t1,0(t0)
2:  j 2b
.org 0x2000
fetch_entry:
    c.nop
fault:
    .2byte 0x8693
bad_high:
    .2byte 0x0016
    c.nop
.section .tohost,"aw"
.balign 4
.globl tohost
tohost: .word 0
