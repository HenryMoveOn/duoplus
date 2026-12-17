#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "?"; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
static uint64_t ptr(uint64_t slot) { return R8(slot) & 0xfffffffffffULL; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t cls = ptr(0x1d3e8);
    uint64_t ro = ptr(cls + 32);
    uint64_t m = ptr(ro + 32);
    printf("cls=%llx ro=%llx m=%llx\n", cls, ro, m);
    printf("hdr=%08x count=%u\n", R4(m), R4(m + 4));
    uint64_t e = m + 8;
    printf("e=%llx d0=%d\n", e, R4s(e));
    printf("nm slot=%llx raw=%016llx\n", e + R4s(e), R8(e + R4s(e)));
    uint64_t nm = ptr(e + R4s(e));
    printf("nm=%llx %s\n", nm, C(nm));
    return 0;
}
