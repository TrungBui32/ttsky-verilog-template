.option rvc
.option norelax
.section .text.init
.globl _start
_start:
    la sp,stack
    la t0,unexpected
    csrw mtvec,t0
    li s0,0
    li s1,0
    .balign 4
    c.nop
    .option push
    .option norvc
    addi s0,s0,1
    addi s1,s1,2
    addi s0,s0,3
    .option pop
    c.addi s1,1
    li t6,4
    bne s0,t6,fail
    li t6,3
    bne s1,t6,fail
    li a0,77
    c.swsp a0,0(sp)
    c.lwsp a1,0(sp)
    c.li a2,1
    c.add a2,a1
    li t6,78
    bne a2,t6,fail
    la s0,data
    c.li a0,-1
    c.sw a0,0(s0)
    c.lw a1,0(s0)
    c.addi a1,1
    bnez a1,fail
    c.li s0,0
    c.li s1,15
1:  c.addi s0,1
    c.addi s1,-1
    c.bnez s1,1b
    li t6,15
    bne s0,t6,fail
    c.jal function
returned_cjal:
    la t6,returned_cjal
    bne ra,t6,fail
    li t6,16
    bne s0,t6,fail
    la s1,function
    c.jalr s1
returned_cjalr:
    la t6,returned_cjalr
    bne ra,t6,fail
    li t6,17
    bne s0,t6,fail
    la s1,function
    .balign 4
    c.nop
    .option push
    .option norvc
    jalr ra,0(s1)
    .option pop
returned_jalr:
    la t6,returned_jalr
    bne ra,t6,fail
    li t6,18
    bne s0,t6,fail
    la s1,halfword_target
    c.jr s1
    j fail
    .balign 4
    c.nop
halfword_target:
    la t0,tohost
    li t1,1
    sw t1,0(t0)
2:  j 2b
function:
    c.addi s0,1
    c.jr ra
.balign 4
unexpected:
fail:
    la t0,tohost
    li t1,3
    sw t1,0(t0)
3:  j 3b
.section .data
.balign 16
data: .word 0
.space 128
stack: .space 128
.section .tohost,"aw"
.balign 4
.globl tohost
tohost: .word 0
