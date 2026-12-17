#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "?"; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
// decode a chained fixup pointer slot into an in-file vm address (0 if bind/unusable)
static uint64_t fixp(uint64_t slot) {
    uint64_t raw = R8(slot);
    uint64_t auth = raw >> 63, bind = (raw >> 62) & 1;
    if (bind) return 0;
    if (auth) return raw & 0xFFFFFFFF;              // auth rebase: target is 32-bit runtimeOffset
    return raw & 0x7FFFFFFFFFFFULL;                  // plain rebase: 43-bit target
}
static void dml(uint64_t m, int ic) {
    if (!m || m + 8 > L) return;
    uint32_t count = R4(m + 4);
    for (uint32_t k = 0; k < count && k < 600; k++) {
        uint64_t e = m + 8 + k * 12;
        int32_t d0 = R4s(e);
        uint64_t nm = fixp(e + d0);
        printf("  %c %-46s\n", ic ? '+' : '-', nm && nm < L ? C(nm) : "?");
    }
}
int main(int argc, char **argv) {
    @autoreleasepool {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t classlist = strtoull(argv[2], 0, 0);
    int n = atoi(argv[3]);
    for (int i = 0; i < n; i++) {
        uint64_t cls = fixp(classlist + i * 8);
        uint64_t ro = fixp(cls + 32);
        printf("\n=== %s\n", ro ? C(R4(ro + 24)) : "?");
        if (!ro) continue;
        dml(fixp(ro + 32), 0);
        uint64_t meta = fixp(cls);
        if (meta) {
            uint64_t mro = fixp(meta + 32);
            if (mro) dml(fixp(mro + 32), 1);
        }
    }
    }
    return 0;
}
