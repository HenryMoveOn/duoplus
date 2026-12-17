#include <stdio.h>
#include <dlfcn.h>
int main(int argc,char**argv){void*h=dlopen(argv[1],RTLD_NOW); if(!h){printf("fail: %s\n",dlerror());return 1;} int(*f)(void)=dlsym(h,"dummyfn"); printf("ok %d\n",f?f():-1); return 0;}
