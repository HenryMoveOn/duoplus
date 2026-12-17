#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint32_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t classlist = 0x1d3e8;
    for (int i = 0; i < 8; i++) {
        uint64_t cls = R8(classlist + i*8) & 0xfffffffffffULL;
        uint64_t ro = R8(cls + 32) & 0xfffffffffffULL;
        uint64_t ip = R8(ro + 48) & 0xfffffffffffULL;
        printf("== %s: ", C(R4(ro + 24)));
        if (!ip) { printf("(no ivars)\n"); continue; }
        uint32_t count = R4(ip + 4);
        printf("\n");
        for (uint32_t k = 0; k < count; k++) {
            uint64_t e = ip + 8 + k * 24;
            uint32_t nm = R4(e), ty = R4(e + 4);
            uint64_t off = *(uint64_t *)(B + e + 12);
            printf("   %-30s %-10s +%llu\n", C(nm), C(ty), off);
        }
    }
    return 0;
}
