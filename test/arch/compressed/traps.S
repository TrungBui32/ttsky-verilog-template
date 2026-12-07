.option rvc
.option norelax
.section .text.init
.globl _start
.macro EXPECT cause,value,location,resume
    li s2,\cause
    li s3,\value
    la s4,\location
    la s5,\resume
.endm
_start:
    la t0,handler
    csrw mtvec,t0
    li s6,0
    EXPECT 2,0,illegal16,resume1
    .balign 4
    c.nop
illegal16: .2byte 0
resume1:
    EXPECT 2,0x2000,float16,resume2
    .balign 4
    c.nop
float16: .2byte 0x2000
resume2:
    EXPECT 2,0x1082,rv64shift,resume3
    .balign 4
    c.nop
rv64shift: .2byte 0x1082
resume3:
    EXPECT 2,-1,illegal32,resume4
    .balign 4
    c.nop
illegal32: .word 0xffffffff
resume4:
    li s2,3
    la s3,break16
    la s4,break16
    la s5,resume5
    .balign 4
    c.nop
break16: c.ebreak
resume5:
    li t0,5
    bne s6,t0,fail
    la t0,tohost
    li t1,1
    sw t1,0(t0)
1:  j 1b
.balign 4
handler:
    csrr t0,mcause
    bne t0,s2,fail
    csrr t0,mepc
    bne t0,s4,fail
    csrr t0,mtval
    bne t0,s3,fail
    addi s6,s6,1
    csrw mepc,s5
    mret
fail:
    la t0,tohost
    li t1,3
    sw t1,0(t0)
2:  j 2b
.section .tohost,"aw"
.balign 4
.globl tohost
tohost: .word 0
