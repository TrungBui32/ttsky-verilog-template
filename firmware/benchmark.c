typedef unsigned u32;
volatile u32 words[32];
volatile u32 answer;
int main(void){
 for(u32 i=0;i<32;i++)words[i]=i^0x5eed0000u;
 u32 sum=0x12345678;
 *(volatile u32*)0xffff0060u=12;
 for(u32 round=0;round<8;round++)for(u32 i=0;i<32;i++){
  sum=(sum<<5)|(sum>>27);sum^=words[i]+round;words[i]=sum;
 }
 answer=sum;
 *(volatile u32*)0xffff0060u=sum==BENCH_EXPECTED?28:4;
 for(;;){}
}
