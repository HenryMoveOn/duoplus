#import <Foundation/Foundation.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    const uint8_t *b = d.bytes; uint64_t n = d.length;
    for (uint64_t i = 0; i + 8 <= n; i += 8) {
        double v; memcpy(&v, b + i, 8);
        if (v != 0 && v > -1e6 && v < 1e6 && v != (long)v && v == v) printf("%06llx %g\n", i, v);
        if (v == 0 || v == 1 || v == 2 || v == 10 || v == 3 || v == 4 || v == 5 || v == 6 || v == 8 || v == 100) printf("%06llx [int] %g\n", i, v);
    }
    return 0;
}
