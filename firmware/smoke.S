.option norvc
.option norelax
.section .text.init
.globl _start
_start:
 li a0,0xffff0060
 li a1,20
 sw a1,0(a0)
1:j 1b
