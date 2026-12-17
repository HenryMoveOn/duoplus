#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

static void dumpIvars(Class cls) {
    unsigned n = 0;
    Ivar *ivs = class_copyIvarList(cls, &n);
    printf("== %s ivars (%u)\n", class_getName(cls), n);
    for (unsigned i = 0; i < n; i++) {
        printf("  ivar %s : %s off=%td\n", ivar_getName(ivs[i]), ivar_getTypeEncoding(ivs[i]), ivar_getOffset(ivs[i]));
    }
    free(ivs);
}
static void dumpMethods(Class cls, BOOL meta) {
    Class c = meta ? object_getClass(cls) : cls;
    unsigned n = 0;
    Method *ms = class_copyMethodList(c, &n);
    printf("== %s%s methods (%u)\n", meta ? "+" : "-", class_getName(cls), n);
    for (unsigned i = 0; i < n; i++) {
        printf("  %s %s\n", meta ? "+" : "-", sel_getName(method_getName(ms[i])));
    }
    free(ms);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) { printf("usage: duoprobe <dylib>\n"); return 1; }
        void *h = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
        if (!h) { printf("dlopen failed: %s\n", dlerror()); return 2; }
        printf("dlopen ok\n");
        const char *names[] = {"AxsDuoRevealAnimator", "AxsDuoCombinedView", "AxsConfig", "AxsDuoBatteryMask"};
        for (int k = 0; k < 4; k++) {
            Class cls = objc_getClass(names[k]);
            if (!cls) { printf("missing class %s\n", names[k]); continue; }
            dumpIvars(cls);
            dumpMethods(cls, NO);
            dumpMethods(cls, YES);
        }
        // Easing function probe
        void *sym = dlsym(h, "AxsDuoRevealProgressForValue");
        printf("progress sym=%p\n", sym);
        if (sym) {
            double (*fn)(double) = (double (*)(double))sym;
            for (double x = 0.0; x <= 1.001; x += 0.1) printf("  ease(%.2f)=%.4f\n", x, fn(x));
        }
    }
    return 0;
}
