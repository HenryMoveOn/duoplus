#import <Foundation/Foundation.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    const uint8_t *b = d.bytes; uint64_t n = d.length;
    for (uint64_t i = 0; i + 8 <= n; i += 4) {
        double v; memcpy(&v, b + i, 8);
        if (v != v) continue;
        if (v < 1e-3 && v > -1e-3) continue;
        if (v > 1e7 || v < -1e7) continue;
        double iv = (double)(long)v;
        if (v == iv && (iv == 0 || iv == 1)) continue;
        printf("%06llx %g\n", i, v);
    }
    return 0;
}
