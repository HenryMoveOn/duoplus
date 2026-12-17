#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
typedef struct { uint32_t magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved; } mh64;
int main(int argc,char**argv){FILE*f=fopen(argv[1],"rb");fseek(f,0,SEEK_END);long sz=ftell(f);fseek(f,0,SEEK_SET);uint8_t*b=malloc(sz);fread(b,1,sz,f);mh64*h=(mh64*)b;printf("magic=%x cputype=%x sub=%x filetype=%x ncmds=%u flags=%x\n",h->magic,h->cputype,h->cpusubtype,h->filetype,h->ncmds,h->flags);uint8_t*p=b+32;for(uint32_t i=0;i<h->ncmds;i++){uint32_t cmd=*(uint32_t*)p,cs=*(uint32_t*)(p+4);if(cmd==0x19){char*n=(char*)(p+8);printf("SEG %s\n",n);}else if(cmd==0x80000033) printf("LC_DYLD_CHAINED_FIXUPS\n");else if(cmd==0x80000034) printf("LC_DYLD_EXPORTS_TRIE\n");else if(cmd==0x2) printf("LC_SYMTAB\n");else if(cmd==0x80000028) printf("LC_MAIN\n");else if(cmd==0xc) printf("LC_LOAD_DYLIB\n");else if(cmd==0x1b) printf("LC_UUID\n");p+=cs;}return 0;}
