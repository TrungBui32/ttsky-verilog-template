"""Handle old GCC's implicit Zicsr/Zifencei and newer explicit ISA names."""
import functools,os,subprocess
@functools.lru_cache()
def march(prefix,base="rv32e"):
    if os.environ.get('RISCV_MARCH'):return os.environ['RISCV_MARCH']
    expanded=base+'_zicsr_zifencei'
    abi='ilp32e' if base.startswith('rv32e') else 'ilp32'
    # Assemble the instructions we need: preprocessing neither checks assembler
    # extension support nor works with an ABI incompatible with the base ISA.
    errors=[]
    for candidate in (expanded,base):
        result=subprocess.run([prefix+'gcc','-march='+candidate,'-mabi='+abi,
            '-x','assembler','-c','-','-o','/dev/null'],
            input='.text\ncsrr a0, mstatus\nfence.i\n',capture_output=True,text=True)
        if result.returncode==0:return candidate
        errors.append(candidate+':\n'+result.stderr)
    raise RuntimeError('Toolchain cannot assemble Zicsr/Zifencei with '+abi+'\n'+'\n'.join(errors))
