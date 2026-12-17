#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t low(uint64_t raw) { return raw & 0xfffffffffffULL; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t m = strtoull(argv[2], 0, 0);
    uint32_t count = R4(m + 4);
    for (uint32_t k = 0; k < count && k < 200; k++) {
        uint64_t e = m + 8 + k * 16;
        uint64_t selref = low(R4(e + 12));
        uint64_t sel = low(R8(selref));
        printf("   %-40s  imp=%llx  %s\n", sel ? C(sel) : "?", low(R4(e + 4)), C(low(R4(e + 8))));
    }
    return 0;
}
