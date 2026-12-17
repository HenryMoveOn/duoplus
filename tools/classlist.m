#import <Foundation/Foundation.h>
#import <mach-o/loader.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    uint8_t *b = (uint8_t *)d.bytes;
    uint64_t off = strtoull(argv[2], 0, 0);
    int n = argc > 3 ? atoi(argv[3]) : 8;
    for (int i = 0; i < n; i++) { uint64_t v = *(uint64_t *)(b + off + i * 8); printf("%06llx %016llx  target=%llx auth=%llu bind=%llu\n", (unsigned long long)(off + i*8), v, v & 0xfffffffffffULL, v >> 63, (v >> 62) & 1); }
    return 0;
}
