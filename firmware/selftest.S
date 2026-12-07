# Board/integration self-test. GPIO0=pass, GPIO1=fail; only external RAM is used.
.option norvc
.option norelax
.section .text.init
.globl _start
_start:
    li sp,0x80800000
    la t0,handler
    csrw mtvec,t0
    li s9,0
    li a0,0x807ffffc
    li a1,0x1234abcd
    sw a1,0(a0)
    lw a2,0(a0)
    bne a1,a2,fail
    lbu a2,3(a0)
    li t0,0x12
    bne a2,t0,fail
    lh a2,0(a0)
    li t0,-21555
    bne a2,t0,fail
    li a1,0x5678
    sh a1,2(a0)
    lw a2,0(a0)
    li t0,0x5678abcd
    bne a2,t0,fail
    li a1,1
    amoadd.w.aqrl a2,a1,(a0)
    bne a2,t0,fail
    lr.w a2,(a0)
    addi a2,a2,1
    sc.w a3,a2,(a0)
    bnez a3,fail
    lw a3,0(a0)
    bne a2,a3,fail
    li a1,-21
    li a2,3
    mul a3,a1,a2
    li t0,-63
    bne a3,t0,fail
    div a3,a1,a2
    li t0,-7
    bne a3,t0,fail
    li s10,4
    li s11,0x80001001
    lw a3,0(s11)
    li s10,6
    sw a3,0(s11)
    li s10,5
    li s11,0x80800000
    lw a3,0(s11)
    li s10,7
    sw a3,0(s11)
    li s11,0x00400000
    sw a3,0(s11)
    li t0,5
    bne s9,t0,fail
    la t0,patch
    li t1,0x00b00513  # addi a0,x0,11
    sw t1,0(t0)
    fence
    fence.i
    jal ra,patch
    li t0,11
    bne a0,t0,fail
    li t0,0xffff0060
    li t1,1
    sw t1,0(t0)
1:  j 1b
.balign 4
patch:
    addi a0,zero,7
    jalr zero,0(ra)
.balign 4
handler:
    csrr t5,mcause
    bne t5,s10,fail
    csrr t5,mtval
    bne t5,s11,fail
    addi s9,s9,1
    csrr t5,mepc
    addi t5,t5,4
    csrw mepc,t5
    mret
fail:
    li t0,0xffff0060
    li t1,2
    sw t1,0(t0)
2:  j 2b
