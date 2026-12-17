#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "?"; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
static uint64_t low(uint64_t raw) { return raw & 0xfffffffffffULL; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t cls = 0x22618;
    uint64_t ro = low(R8(cls + 32));
    uint64_t m = low(R8(ro + 32));
    printf("cls=%llx ro=%llx m=%llx L=%llu\n", cls, ro, m, L);
    printf("m+8: %llx\n", m+8);
    uint32_t count = R4(m + 4);
    printf("count=%u\n", count);
    for (uint32_t k = 0; k < 4; k++) {
        uint64_t e = m + 8 + k * 12;
        int32_t d0 = R4s(e), d1 = R4s(e + 4);
        printf("e=%llx d0=%d d1=%d low8(e+d0)=%llx\n", e, d0, d1, low(R8(e+d0)));
    }
    return 0;
}
