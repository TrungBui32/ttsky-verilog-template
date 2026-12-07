.option rvc
.section .text.init
.globl _start
_start:
    li t0,0xffff0060
    li t1,1
    sw t1,0(t0)
1:  j 1b
