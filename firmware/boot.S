.option rvc
.option norelax
.section .text.init
.globl _start
_start:
    li sp,0x80800000
    li s0,0xffff0000
    li s1,0x80000000
    li t1,0x5eedfeed
    sw t1,0(s1)
    lw t2,0(s1)
    bne t1,t2,memory_error
restart:
    li a0,0x3e
    call putc
    li s1,0
    li s2,0
length:
    call getc
    sll a0,a0,s2
    or s1,s1,a0
    addi s2,s2,8
    li t0,32
    bne s2,t0,length
    li t0,2
    bltu s1,t0,bad
    li t0,0x00800000
    bgtu s1,t0,bad
    li s2,0x80000000
    li s3,0
payload:
    call getc
    add s3,s3,a0
    sb a0,0(s2)
    lbu t1,0(s2)
    bne a0,t1,memory_error
    addi s2,s2,1
    addi s1,s1,-1
    bnez s1,payload
    li s1,0
    li s2,0
checksum:
    call getc
    sll a0,a0,s2
    or s1,s1,a0
    addi s2,s2,8
    li t0,32
    bne s2,t0,checksum
    bne s1,s3,bad
    fence rw,rw
    fence.i
    li a0,0x4b
    call putc
    li t0,0x80000000
    jr t0
bad:
    li a0,0x45
    call putc
    j restart
memory_error:
    li a0,0x4d
    call putc
1:  j 1b
getc:
    lw t0,0(s0)
    beqz t0,getc
    lbu a0,4(s0)
    ret
putc:
    lw t0,8(s0)
    beqz t0,putc
    sb a0,12(s0)
    ret
