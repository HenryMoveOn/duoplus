#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint32_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t ip = strtoull(argv[2], 0, 0);
    uint32_t count = R4(ip + 4);
    printf("count=%u\n", count);
    for (uint32_t k = 0; k < count; k++) {
        uint64_t e = ip + 8 + k * 32;   // guess entry size 32
        printf("%-3u @%llx : %08x %08x | %08x %08x | %08x %08x | %08x %08x\n", k, e,
            R4(e), R4(e+4), R4(e+8), R4(e+12), R4(e+16), R4(e+20), R4(e+24), R4(e+28));
    }
    return 0;
}
