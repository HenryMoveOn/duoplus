#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
static uint64_t tgt(uint64_t raw) { int k = (int)(raw >> 62); if (k == 0) return raw & 0x7FFFFFFFFFFFULL; if (k == 1) return raw & 0xFFFFFFFF; return 0; }
static int64_t sext(uint64_t v, int bits) { uint64_t m = 1ULL << (bits - 1); return (int64_t)((v ^ m) - m); }
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "?"; }
// simple arm64 scanner: decode ADRP+ADD/ADRP+LDR pairs to find referenced addresses
static void scan(uint64_t start, uint64_t len, const char *tag) {
    for (uint64_t p = start; p + 4 <= start + len; p += 4) {
        uint32_t w = (uint32_t)R4(p);
        if ((w & 0x9F000000) == 0x90000000) { // ADRP
            int64_t imm = sext((((w >> 5) & 0x7FFFF) << 2) | ((w >> 29) & 3), 21);
            uint64_t page = (p & ~0xFFFULL) + (imm << 12);
            uint32_t w2 = (uint32_t)R4(p + 4);
            if ((w2 & 0x7F800000) == 0x11000000) { // ADD imm
                uint64_t off = ((w2 >> 10) & 0xFFF) << 12 | ((w2 >> 10) & 0xFFF) >> 6; // crude
                uint64_t add = (w2 >> 10) & 0xFFF;
                uint64_t addr = page + add;
                if (addr < L) printf("%s %06llx: adrp+add %06llx \"%s\"\n", tag, p, addr, C(addr));
            }
        }
    }
}
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t s = strtoull(argv[2], 0, 0), e = strtoull(argv[3], 0, 0);
    scan(s, e - s, argv[4] ? argv[4] : "");
    return 0;
}
