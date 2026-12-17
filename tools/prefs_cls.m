#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t tgt(uint64_t raw) { int k = (int)(raw >> 62); if (k == 0) return raw & 0x7FFFFFFFFFFFULL; if (k == 1) return raw & 0xFFFFFFFF; return 0; }
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "?"; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t list = strtoull(argv[2], 0, 0);
    for (int i = 0; i < atoi(argv[3]); i++) {
        uint64_t cls = tgt(R8(list + i * 8));
        uint64_t ro = tgt(R8(cls + 32));
        printf("class %s ro=%llx\n", ro ? C(R4(ro + 24)) : "?", ro);
        uint64_t m = tgt(R8(ro + 32));
        uint32_t cnt = R4(m + 4);
        printf(" inst count=%u\n", cnt);
        for (uint32_t k = 0; k < cnt && k < 40; k++) {
            uint64_t e = m + 8 + k * 12;
            uint64_t nm = tgt(R8(e + *(int32_t *)&(*(const int32_t *)(B + e))));
            printf("   %s\n", nm ? C(nm) : "?");
        }
        uint64_t meta = tgt(R8(cls));
        if (meta) {
            uint64_t mro = tgt(R8(meta + 32));
            uint64_t mm = tgt(R8(mro + 32));
            uint32_t cc = R4(mm + 4);
            printf(" class count=%u\n", cc);
            for (uint32_t k = 0; k < cc && k < 40; k++) {
                uint64_t e = mm + 8 + k * 12;
                int32_t d0 = *(const int32_t *)(B + e);
                uint64_t nm = tgt(R8(e + d0));
                printf("   + %s\n", nm ? C(nm) : "?");
            }
        }
    }
    return 0;
}
