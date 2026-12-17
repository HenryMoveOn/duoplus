#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t low(uint64_t raw) { return raw & 0xfffffffffffULL; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t classlist = 0x1d3e8;
    for (int i = 0; i < 8; i++) {
        uint64_t cls = low(R8(classlist + i*8));
        uint64_t ro = low(R8(cls + 32));
        uint64_t ip = low(R8(ro + 48));
        printf("== %s (ro=%llx ip=%llx)\n", C(low(R4(ro + 24))), ro, ip);
        if (!ip) continue;
        uint32_t count = R4(ip + 4);
        for (uint32_t k = 0; k < count; k++) {
            uint64_t e = ip + 8 + k * 32;
            uint64_t nm = low(R8(e)), ty = low(R8(e + 8));
            uint64_t of = low(R8(e + 16)) & 0xffffffff;
            printf("   %-26s %-14s @%llu\n", nm ? C(nm) : "<null>", ty ? C(ty) : "<null>", of);
        }
    }
    return 0;
}
