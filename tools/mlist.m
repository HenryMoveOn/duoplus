#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
static uint64_t tgt(uint64_t raw) { int k = (int)(raw >> 62); if (k == 0) return raw & 0x7FFFFFFFFFFFULL; if (k == 1) return raw & 0xFFFFFFFF; return 0; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t m = strtoull(argv[2], 0, 0);
    uint32_t count = R4(m + 4);
    for (uint32_t k = 0; k < count && k < 500; k++) {
        uint64_t e = m + 8 + k * 12;
        int32_t d0 = R4s(e);
        uint64_t nm = tgt(R8(e + d0));
        uint64_t imp = e + 8 + R4s(e + 8);
        printf("  %-50s imp=%06llx\n", nm < L ? (const char *)(B + nm) : "?", imp);
    }
    return 0;
}
