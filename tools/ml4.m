#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
static uint64_t low(uint64_t raw) { return raw & 0xfffffffffffULL; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t m = strtoull(argv[2], 0, 0);
    uint32_t count = R4(m + 4);
    for (uint32_t k = 0; k < count && k < 12; k++) {
        uint64_t e = m + 8 + k * 12;
        int32_t d0 = R4s(e), d1 = R4s(e + 4);
        uint64_t nme = e + d0, typee = e + 4 + d1;
        uint64_t nm = low(R8(nme));
        uint64_t ty = low(R8(typee));
        uint64_t imp = e + 8 + R4s(e + 8);
        printf("  %-38s type=%-14s imp=%llx\n", nm ? C(nm) : "?", ty ? C(ty) : "", imp);
    }
    return 0;
}
