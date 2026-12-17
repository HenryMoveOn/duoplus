#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static int64_t sext(uint64_t v, int bits) { uint64_t m = 1ULL << (bits - 1); return (int64_t)((v ^ m) - m); }
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "?"; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t s = strtoull(argv[2], 0, 0), e = strtoull(argv[3], 0, 0);
    for (uint64_t p = s; p + 8 <= e; p += 4) {
        uint32_t w = (uint32_t)R4(p);
        printf("%06llx %08x\n", p, w);
    }
    return 0;
}
