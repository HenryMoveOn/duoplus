#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t fix(uint64_t raw) {
    uint64_t auth = raw >> 63, bind = (raw >> 62) & 1;
    if (!auth && !bind && (raw >> 51) == 0) return raw & 0xfffffffffffULL;
    return 0;
}
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t classlist = 0x1d3e8;
    for (int i = 0; i < 8; i++) {
        uint64_t cls = R8(classlist + i*8) & 0xfffffffffffULL;
        uint64_t ro = R8(cls + 32) & 0xfffffffffffULL;
        uint64_t ipRaw = R8(ro + 48);
        uint64_t ip = fix(ipRaw);
        printf("== %s:\n", C(R4(ro + 24)));
        if (!ip) continue;
        uint32_t count = R4(ip + 4);
        for (uint32_t k = 0; k < count; k++) {
            uint64_t e = ip + 8 + k * 32;
            printf("   %-26s %-14s %s\n", C(fix(R8(e))), C(fix(R8(e + 8))), C(fix(R8(e + 16))));
        }
    }
    return 0;
}
