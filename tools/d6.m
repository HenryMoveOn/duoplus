#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "?"; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
static uint64_t plainptr(uint64_t slot) { uint64_t r = R8(slot); if ((r >> 63) || ((r >> 62) & 1)) return 0; return r & 0xfffffffffffULL; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t cls = 0x22618;
    uint64_t ro = R8(cls + 32) & 0xfffffffffffULL;
    uint64_t m = R8(ro + 32) & 0xfffffffffffULL;
    printf("ro=%llx m=%llx hdr=%08x count=%u\n", ro, m, R4(m), R4(m + 4));
    for (uint32_t k = 0; k < 3; k++) {
        uint64_t e = m + 8 + k * 12;
        int32_t d0 = R4s(e), d1 = R4s(e + 4);
        uint64_t nm = plainptr(e + d0);
        uint64_t ty = plainptr(e + 4 + d1);
        printf("k=%u e=%llx d0=%d nm=%llx %s | d1=%d ty=%llx %s\n", k, e, d0, nm, nm ? C(nm) : "?", d1, ty, ty ? C(ty) : "");
    }
    return 0;
}
