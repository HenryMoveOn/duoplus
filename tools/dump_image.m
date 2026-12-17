#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

// Dump every class, method, ivar, property of an image given its path.
// Usage: dump_image <path-to-dylib>  (loads the image with dlopen, then prints the metadata of classes defined inside it)
int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) return 1;
        const char *path = argv[1];
        void *handle = dlopen(path, RTLD_NOW);
        if (!handle) { fprintf(stderr, "dlopen: %s\n", dlerror()); return 1; }
        // find image
        Dl_info info;
        if (!dladdr(handle, &info)) { fprintf(stderr, "no info\n"); return 1; }
        const char *img = info.dli_fname;
        unsigned int count = 0;
        const char * const *names = objc_copyClassNamesForImage(img, &count);
        printf("image %s classes %u\n", img, count);
        for (unsigned i = 0; i < count; i++) {
            Class cls = objc_getClass(names[i]);
            printf("\n=== %s (super %s)\n", class_getName(cls), class_getSuperclass(cls) ? class_getName(class_getSuperclass(cls)) : "-");
            unsigned int mcount = 0;
            Method *methods = class_copyMethodList(cls, &mcount);
            for (unsigned j = 0; j < mcount; j++) {
                printf("  %c %s  %s\n", class_isMetaClass(cls) ? '-' : '+', sel_getName(method_getName(methods[j])), method_getTypeEncoding(methods[j]));
            }
            free(methods);
            unsigned int ivcount = 0;
            Ivar *ivars = class_copyIvarList(cls, &ivcount);
            for (unsigned j = 0; j < ivcount; j++) {
                printf("  ivar %s %s\n", ivar_getName(ivars[j]), ivar_getTypeEncoding(ivars[j]));
            }
            free(ivars);
            unsigned int pcount = 0;
            objc_property_t *props = class_copyPropertyList(cls, &pcount);
            for (unsigned j = 0; j < pcount; j++) {
                printf("  prop %s %s\n", property_getName(props[j]), property_getAttributes(props[j]));
            }
            free(props);
        }
    }
    return 0;
}
