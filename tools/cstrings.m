#import <Foundation/Foundation.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    const uint8_t *b = d.bytes; uint64_t n = d.length;
    uint64_t start = strtoull(argv[2], 0, 0), size = strtoull(argv[3], 0, 0);
    uint64_t i = start, end = start + size;
    if (end > n) end = n;
    while (i < end) {
        const char *s = (const char *)(b + i);
        size_t len = strnlen(s, end - i);
        if (len >= 4) { printf("%06llx %s\n", i, s); }
        i += len + 1;
    }
    return 0;
}
