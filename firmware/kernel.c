/* Hardware exercise kernel, not a complete OS or Ethernet stack.
 * HTTP is tested over a paced UART stream; SPI is a pin-level byte exchange.
 */
typedef unsigned u32;
#define MMIO(a) (*(volatile u32 *)(a))
#define TIMER MMIO(0xffff0080u)
#define GPIO MMIO(0xffff0060u)
#define INPUT MMIO(0xffff0064u)
volatile u32 ticks,expected_fault,fault_value,fault_count;
volatile u32 factor_a=12345,factor_b=37;
extern void trap_entry(void);
static void putc(int c){while(!(MMIO(0xffff0008u)&1)){} MMIO(0xffff000cu)=(u32)c;}
static int getc(void){while(!(MMIO(0xffff0000u)&1)){}return (int)(MMIO(0xffff0004u)&255);}
static void puts(const char *s){while(*s)putc(*s++);}
static void fail(void){puts("FAIL\n");for(;;){}}
void trap_c(void){
 u32 cause;__asm__ volatile("csrr %0,mcause":"=r"(cause));
 if(cause==0x80000007u){ticks++;TIMER=20000;return;}
 u32 value,epc;
 __asm__ volatile("csrr %0,mtval":"=r"(value));
 if(cause!=expected_fault || value!=fault_value)fail();
 fault_count++;expected_fault=0;
 __asm__ volatile("csrr %0,mepc":"=r"(epc));
 __asm__ volatile("csrw mepc,%0"::"r"(epc+4));
}
static unsigned spi_byte(unsigned value){
 unsigned received=0;
 GPIO=0; /* CS low, SCK low */
 for(unsigned i=0;i<8;i++){
  unsigned pins=(value&128)?2:0;
  GPIO=pins;GPIO=pins|1;
  received=(received<<1)|(INPUT&1);
  GPIO=pins;value<<=1;
 }
 GPIO=4;return received;
}
int main(void){
 if(ticks!=0)fail();
 __asm__ volatile("csrw mtvec,%0"::"r"(trap_entry));
 expected_fault=7;fault_value=0x00400000;
 __asm__ volatile("sw zero,0(%0)"::"r"(fault_value):"memory");
 expected_fault=5;fault_value=0x80800000;
 __asm__ volatile("lw t0,0(%0)"::"r"(fault_value):"t0","memory");
 if(fault_count!=2 || expected_fault!=0)fail();
 u32 a=factor_a,b=factor_b;
 if(a*b!=456765 || a/b!=333 || a%b!=24)fail();
 __asm__ volatile("csrw mtvec,%0"::"r"(trap_entry));
 __asm__ volatile("csrw mie,%0"::"r"(128));
 TIMER=20000;
 __asm__ volatile("csrsi mstatus,8");
 if(spi_byte(0x5a)!=0xa6)fail();
 while(ticks<3){}
 __asm__ volatile("csrci mstatus,8");TIMER=0;
 puts("READY\n");
 static const char prefix[]="GET /";
 unsigned index=0,last=0,ok=1;
 for(;;){
  int c=getc();
  if(index<5 && c!=prefix[index])ok=0;
  index++;
  if(c=='\n' && last=='\n')break;
  if(c!='\r')last=(unsigned)c;
 }
 if(!ok)fail();
 puts("HTTP/1.0 200 OK\r\nContent-Length: 15\r\nContent-Type: text/html\r\nConnection: close\r\n\r\n<h1>rv32e</h1>\n");
 GPIO=20;
 for(;;){}
}
