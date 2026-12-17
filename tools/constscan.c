#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

static uint8_t *b; static long sz;

static double fmov_d(uint32_t w){
    int imm8=(w>>13)&0xff;
    if(imm8==0) return 0.0;
    int sign=(imm8>>7)&1;
    int b6=(imm8>>6)&1;
    int frac=imm8 & 0x3f;
    uint64_t bits;
    if(b6){ // exponent 0x3F? empirically 0x1E6E1000(imm 0x70)->1.0
        bits=((uint64_t)sign<<63) | ((uint64_t)0x3ff<<52) | ((uint64_t)frac<<46);
    } else {
        bits=((uint64_t)sign<<63) | ((uint64_t)0x400<<52) | ((uint64_t)frac<<46);
    }
    double d; memcpy(&d,&bits,8); return d;
}
static float fmov_s(uint32_t w){
    int imm8=(w>>13)&0xff;
    if(imm8==0) return 0.0f;
    int sign=(imm8>>7)&1; int b6=(imm8>>6)&1; int frac=imm8&0x3f;
    uint32_t bits;
    if(b6) bits=((uint32_t)sign<<31)|((uint32_t)127<<23)|((uint32_t)frac<<17);
    else bits=((uint32_t)sign<<31)|((uint32_t)128<<23)|((uint32_t)frac<<17);
    float f; memcpy(&f,&bits,4); return f;
}
int main(int argc,char**argv){
    FILE*f=fopen(argv[1],"rb");fseek(f,0,SEEK_END);sz=ftell(f);fseek(f,0,SEEK_SET);b=malloc(sz);fread(b,1,sz,f);fclose(f);
    long start=strtol(argv[2],0,16), end=strtol(argv[3],0,16);
    for(long p=start;p<end;p+=4){
        uint32_t x=*(uint32_t*)(b+p);
        // BL
        if((x&0xFC000000u)==0x94000000u){int32_t im=(int32_t)(x&0x03FFFFFF);if(im&0x02000000)im|=0xFC000000;printf("%lx: BL %lx\n",p,(long)(p+(int64_t)im*4));}
        // LDR literal SIMD
        if((x&0x3F000000u)==0x1C000000u){
            int opc=(x>>30)&3; int32_t im=(int32_t)((x>>5)&0x7FFFF); if(im&0x40000)im|=~0x7FFFF; long la=p+(int64_t)im*4;
            if(la>=0&&la<sz){
                if(opc==0){float v;memcpy(&v,b+la,4);printf("%lx: ldrS %lx = %.8g\n",p,la,v);}
                else if(opc==1){double v;memcpy(&v,b+la,8);printf("%lx: ldrD %lx = %.8g\n",p,la,v);}
                else if(opc==2){float q[4];memcpy(q,b+la,16);printf("%lx: ldrQ %lx = [%.6g %.6g %.6g %.6g]\n",p,la,q[0],q[1],q[2],q[3]);}
            }
        }
        // FMOV d/s immediate
        if((x&0x7FE01FE0u)==0x1E601000u){printf("%lx: fmovD #%.8g\n",p,fmov_d(x));}
        if((x&0x7FE01FE0u)==0x1E201000u){printf("%lx: fmovS #%.8g\n",p,(double)fmov_s(x));}
    }
    return 0;
}
