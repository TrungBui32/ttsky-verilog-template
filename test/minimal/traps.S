.option norvc
.option norelax
.section .text.init
.globl _start
_start:
 la t0,handler
 csrw mtvec,t0
 li s0,0
 # CSR read/modify/write and immediate uimm >=16 (not a high register).
 li a0,0x12345678
 csrrw a1,mscratch,a0
 bnez a1,fail
 csrr a1,mscratch
 bne a0,a1,fail
 csrrsi a1,mscratch,31
 bne a0,a1,fail
 csrrci a1,mscratch,31
 li t0,0x1234567f
 bne a1,t0,fail
 csrr a1,mscratch
 li t0,0x12345660
 bne a1,t0,fail
 csrr a1,misa
 li t0,0x40000010
 bne a1,t0,fail
 # Unsupported extensions, privilege and reserved high-register operands.
.macro BAD word,cause
 li s1,\cause
 li a2,\word
 .word \word
.endm
 BAD 0x00100813,2 # ADDI x16,x0,1
 BAD 0x00180513,2 # ADDI a0,x16,1
 BAD 0x01050533,2 # ADD a0,a0,x16
 BAD 0x03050533,2 # MUL a0,a0,x16; M is absent regardless of operand.
 BAD 0x02050533,2 # MUL a0,a0,a0
 BAD 0x10000073,2 # unsupported privileged instruction
 BAD 0x10200073,2 # SRET
 BAD 0x34081073,2 # CSRRW x0,mscratch,x16
 BAD 0xf1409073,2 # CSRRW x0,mhartid,ra: read-only write
 BAD 0xc0002573,2 # no cycle counter
 # ECALL and EBREAK report zero mtval.
 li s1,11
 li a2,0
 ecall
 li s1,3
 ebreak
 # Misaligned load/store, misaligned taken branch/JALR, and bus access faults.
 li a0,0x80020001
 li a2,0x80020001
 li s1,4
 lw a1,0(a0)
 li s1,6
 sh a1,0(a0)
 li a0,0x90000000
 mv a2,a0
 li s1,5
 lw a1,0(a0)
 li s1,7
 sw a1,0(a0)
 li a0,0x80020002
 mv a2,a0
 li s1,0
 li ra,0x55
 jalr ra,0(a0)
 li t0,0x55
 bne ra,t0,fail
 la a2,bad_branch
 addi a2,a2,2
bad_branch:
 beq zero,zero,.+2
 # Untaken misaligned branch must not trap.
 bne zero,zero,.+2
 li t0,18
 bne s0,t0,fail
 li t0,1
 la t1,tohost
 sw t0,0(t1)
1:j 1b
.balign 4
handler:
 csrr t0,mcause
 bne t0,s1,fail
 csrr t0,mtval
 bne t0,a2,fail
 csrr t0,mstatus
 li t1,0x1800
 bne t0,t1,fail
 addi s0,s0,1
 csrr t0,mepc
 addi t0,t0,4
 csrw mepc,t0
 mret
fail:
 li t0,3
 la t1,tohost
 sw t0,0(t1)
2:j 2b
.section .tohost,"aw"
.balign 8
.globl tohost
tohost:.dword 0
