#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t tgt(uint64_t raw) { int k = (int)(raw >> 62); if (k == 0) return raw & 0x7FFFFFFFFFFFULL; if (k == 1) return raw & 0xFFFFFFFF; return 0; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    // __objc_const 0x20000 size 0x1758, look for pointers to __cfstring objects and numeric values
    uint64_t base = 0x20000, end = 0x21758;
    for (uint64_t p = base; p + 8 <= end; p += 8) {
        uint64_t raw = R8(p);
        uint64_t t = tgt(raw);
        if (t >= 0x1c7c8 && t < 0x1d3e8) {
            // cfstring object at t: [isa][flags][ptr][len]
            uint64_t cp = tgt(R8(t + 8));
            uint32_t len = (uint32_t)R4(t + 16);
            if (cp < L) printf("%06llx cfstr \"%.*s\" (len %u)\n", p, len > 80 ? 80 : (int)len, (const char *)(B + cp), len);
        }
    }
    return 0;
}
