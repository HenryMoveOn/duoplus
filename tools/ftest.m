#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
static uint64_t low(uint64_t raw) { return raw & 0xfffffffffffULL; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t cls = 0x22618; // AxsConfig
    uint64_t ro = low(R8(cls + 32));
    uint64_t m = low(R8(ro + 32));
    printf("ro=%llx m=%llx\n", ro, m);
    if (m) {
        printf("m: %08x %08x\n", R4(m), R4(m + 4));
        uint8_t *p = (uint8_t *)B + m;
        for (int k = 0; k < 60; k++) printf("%02x ", p[k]);
        printf("\n");
    }
    return 0;
}
