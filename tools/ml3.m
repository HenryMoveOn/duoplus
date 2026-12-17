#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t m = strtoull(argv[2], 0, 0);
    uint32_t count = R4(m + 4);
    for (uint32_t k = 0; k < count && k < 12; k++) {
        uint64_t e = m + 8 + k * 16;
        for (int j = 0; j < 16; j++) printf("%02x ", B[e + j]);
        uint64_t f0 = R4(e), f1 = R4(e + 4), f2 = R4(e + 8), f3 = R4(e + 12);
        printf("\n  as hex: %llx %llx %llx %llx\n", f0, f1, f2, f3);
        printf("  e+f0=%llx -> %s\n", e + f0, C(e + f0));
        printf("  f0(abs)=%llx -> %s\n", f0, C(f0));
    }
    return 0;
}
