#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>
int main(int argc, char **argv) { @autoreleasepool {
 dlopen("/System/Library/PrivateFrameworks/SystemStatusUI.framework/SystemStatusUI", RTLD_LAZY);
 for(int i=1;i<argc;i++) { Class c=objc_getClass(argv[i]); printf("CLASS %s super=%s\n",argv[i],c?class_getName(class_getSuperclass(c)):"nil");
 unsigned int n=0; Ivar *iv=class_copyIvarList(c,&n); for(unsigned j=0;j<n;j++)printf(" IV %s %s\n",ivar_getName(iv[j]),ivar_getTypeEncoding(iv[j])); free(iv);
 Method *ms=class_copyMethodList(c,&n); for(unsigned j=0;j<n;j++) printf(" M %s %s\n",sel_getName(method_getName(ms[j])),method_getTypeEncoding(ms[j]));free(ms);
 } }return 0; }
