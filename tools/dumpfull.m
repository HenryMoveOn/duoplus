#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "?"; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
static uint64_t low(uint64_t raw) { return raw & 0xfffffffffffULL; }
static void dml(uint64_t m, int isclass) {
    if (!m || m + 8 > L) return;
    uint32_t count = R4(m + 4);
    for (uint32_t k = 0; k < count && k < 600; k++) {
        uint64_t e = m + 8 + k * 12;
        int32_t d0 = R4s(e), d1 = R4s(e + 4);
        uint64_t nm = low(R8(e + d0)), ty = low(R8(e + 4 + d1));
        uint64_t imp = e + 8 + R4s(e + 8);
        printf("  %c %-46s %-16s %llx\n", isclass ? '+' : '-', nm ? C(nm) : "?", ty && ty < L ? C(ty) : "", imp);
    }
}
int main(int argc, char **argv) {
    @autoreleasepool {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t classlist = strtoull(argv[2], 0, 0);
    int n = atoi(argv[3]);
    for (int i = 0; i < n; i++) {
        uint64_t cls = low(R8(classlist + i*8));
        uint64_t ro = low(R8(cls + 32));
        printf("\n=== %s\n", C(low(R4(ro + 24))));
        dml(low(R8(ro + 32)), 0);
        uint64_t memset_ = low(R8(cls));
        if (memset_ && memset_ < L - 40) dml(low(R8(low(R8(memset_ + 32)) + 32)), 1);
    }
    }
    return 0;
}
