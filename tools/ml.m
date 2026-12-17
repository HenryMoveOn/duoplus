#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t m = strtoull(argv[2], 0, 0);
    printf("hdr %08x %08x\n", R4(m), R4(m + 4));
    for (int k = 0; k < 6; k++) {
        uint64_t e = m + 8 + k * 12;
        printf("ent %llx:", e);
        for (int j = 0; j < 12; j++) printf(" %02x", B[e + j]);
        printf("\n");
        int64_t d0 = (int64_t)*(int32_t *)(B + e), d1 = (int64_t)*(int32_t *)(B + e + 4);
        printf("   +0 -> %llx  %s   +4 -> %llx %s\n", e + d0, C(e + d0), e + 4 + d1, C(e + 4 + d1));
        printf("   name? = %s\n", C(R4(e + 8)));
    }
    return 0;
}
