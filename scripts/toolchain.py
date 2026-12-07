"""Handle old GCC's implicit Zicsr/Zifencei and newer explicit ISA names."""
import functools,os,subprocess
@functools.lru_cache()
def march(prefix,base="rv32e"):
    if os.environ.get('RISCV_MARCH'):return os.environ['RISCV_MARCH']
    expanded=base+'_zicsr_zifencei'
    result=subprocess.run([prefix+'gcc','-march='+expanded,'-mabi=ilp32','-E','-x','c','/dev/null','-o','/dev/null'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    return expanded if result.returncode==0 else base
