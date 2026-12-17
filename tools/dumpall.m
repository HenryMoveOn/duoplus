#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
static uint64_t low(uint64_t raw) { return raw & 0xfffffffffffULL; }
static void dumpML(uint64_t m, const char *tag) {
    if (!m || m >= L - 8) return;
    uint32_t flags = R4(m), count = R4(m + 4);
    printf("  [%s] flags=%x count=%u\n", tag, flags, count);
    for (uint32_t k = 0; k < count && k < 500; k++) {
        uint64_t ent = m + 8 + k * 12;
        int32_t d0 = R4s(ent);
        uint64_t sel = low(R8(ent + d0));
        const char *nm = sel ? C(sel) : "?";
        int32_t d1 = R4s(ent + 4);
        uint64_t tyref = ent + 4 + d1;
        uint64_t ty = low(R8(tyref));
        printf("     %-46s %s\n", nm, ty ? C(ty) : "");
    }
}
int main(int argc, char **argv) {
    @autoreleasepool {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t classlist = 0x1d3e8;
    for (int i = 0; i < 8; i++) {
        uint64_t cls = low(R8(classlist + i*8));
        uint64_t ro = low(R8(cls + 32));
        printf("\n=== %s  cls=%llx ro=%llx\n", C(low(R4(ro + 24))), cls, ro);
        uint64_t m = low(R8(ro + 32));
        dumpML(m, "methods");
        uint64_t pp = low(R8(ro + 64));
        if (pp && pp < L - 8) {
            uint32_t count = R4(pp + 4);
            printf("  [props] count=%u\n", count);
            for (uint32_t k = 0; k < count && k < 100; k++) {
                uint64_t e = pp + 8 + k * 8;
                int32_t d = R4s(e);
                uint64_t nm = low(R8(e + d));
                printf("     %s\n", nm ? C(nm) : "?");
            }
        }
        uint64_t meta = low(R8(cls));
        if (meta && meta < L - 8) {
            uint64_t mro = low(R8(meta + 32));
            if (mro && mro < L - 8) dumpML(low(R8(mro + 32)), "classmethods");
        }
    }
    }
    return 0;
}
