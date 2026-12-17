#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

static uint8_t *buf; static long sz; static uint64_t base=0; static uint64_t textoff=0,textsize=0;

static double fmov_imm(uint32_t w, int *isDouble){
    // FMOV (scalar, immediate): sf bit31, M bit? use known masks 0x1E201000 single, 0x1E601000 double
    uint32_t x = w;
    if ((x & 0x7FE00000u) == 0x1E200000u || (x & 0x7FE00000u)==0x1E600000u) {
        // bits: sf(31) 0 0 1 1 1 1 0 (23-16?) imm8 at 20:13
        int imm8 = (x >> 13) & 0xff;
        int M = (x >> 31) & 1;
        int b = (imm8 >> 6) & 1;
        int e = 0; // reconstruct IEEE
        uint32_t frac = imm8 & 0x3f;
        uint32_t sign = M;
        uint32_t exp, bits;
        if (b) { exp = 0x7f; bits = (sign<<31)|(0xffu<<23)|(frac<<(23-6)); }
        else { // normalized
            int eexp = 0; uint32_t f = frac;
            // value = 2^(exp-3?) * (1 + f/64); find top bit
            eexp = 63 - __builtin_clz(frac ? frac : 1);
            // imm = 1.frac * 2^(imm8 high bits?) Actually imm8 = 1bcdefgh; b = implicit leading 1? 
            // Standard: imm8 encodes abcdefgh with b=bit6 implicit leading 1 for b=0/1? 
            bits = (sign<<31) | ((127 + (imm8>>6==0? -3:0))<<23) | ((frac)<<(23-6));
        }
        float f; memcpy(&f,&bits,4);
        if (isDouble)*isDouble=1;
        return (double)f;
    }
    return NAN;
}

int main(int argc,char**argv){
    if(argc<3)return 1;
    FILE*f=fopen(argv[1],"rb");fseek(f,0,SEEK_END);sz=ftell(f);fseek(f,0,SEEK_SET);buf=malloc(sz);fread(buf,1,sz,f);fclose(f);
    uint64_t target=strtoull(argv[2],0,16);
    textsize=sz;
    for(long off=0; off+4<=sz; off+=4){
        uint32_t w=*(uint32_t*)(buf+off);
        if((w&0xFC000000u)==0x94000000u){ // BL
            int32_t imm=(int32_t)(w & 0x03FFFFFFu);
            if(imm & 0x02000000) imm |= 0xFC000000;
            uint64_t tgt=off + (int64_t)imm*4;
            if(tgt==target){
                printf("BL at %lx -> %lx\n", off, tgt);
                // print literal double loads in previous 0x800 bytes and next 0x20
                long a=off-0x800; if(a<0)a=0;
                for(long p=a;p<off+0x40;p+=4){
                    uint32_t x=*(uint32_t*)(buf+p);
                    if((x&0x5F000000u)==0x1C000000u || (x&0x9F000000u)==0x1C000000u || (x&0x5F000000u)==0x5C000000u || (x&0x9F000000u)==0x5C000000u){
                        int op=(x>>30)&3; // 00=ldr s, 01=ldr d, 10=ldr q
                        int32_t imm19=(int32_t)((x>>5)&0x7FFFF); if(imm19&0x40000)imm19|=~0x7FFFF;
                        uint64_t la=p+(int64_t)imm19*4;
                        if(la>=0 && la+8<=sz){
                            if((x&0x40000000u)==0){ // ldr (literal) 0x1C group: opc bit 31,30
                                // 0x1C000000 bit30=0? 
                            }
                            if(((x>>26)&0x1f)==0x18){ // LDR literal SIMD
                                int opc=(x>>30)&3;
                                if(opc==0){ float v; memcpy(&v,buf+la,4); printf("  litS at %lx -> %.6f\n",p,v);}
                                else if(opc==1){ double v; memcpy(&v,buf+la,8); printf("  litD at %lx -> %.6f\n",p,v);}
                            }
                        }
                    } else if((x&0x7F800000u)==0x1E200000u || (x&0x7F800000u)==0x1E600000u){
                        int d=0; double v=fmov_imm(x,&d); if(!isnan(v)) printf("  fmovImm at %lx -> %.6f\n",p,v);
                    }
                }
            }
        }
    }
    return 0;
}
