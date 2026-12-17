#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
static uint64_t low(uint64_t raw) { return raw & 0xfffffffffffULL; }
static uint64_t fixsel(uint64_t e) { int32_t d = R4s(e); return low(R8(e + d)); }
static void dumplist(uint64_t e, const char *tag) {
    printf("  [%s]\n", tag);
    if (!e || e >= L) return;
    uint32_t flags = R4(e), count = R4(e + 4);
    for (uint32_t k = 0; k < count && k < 400; k++) {
        uint64_t ent = e + 8 + k * 12;
        int32_t d0 = R4s(ent);
        uint64_t selref = ent + d0;
        uint64_t nm = fixsel(selref);
        // types: 4-byte relative at ent+4? entries are 12 bytes? maybe 16
        printf("     %s\n", nm ? C(nm) : "?");
    }
}
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t classlist = 0x1d3e8;
    for (int i = 0; i < 8; i++) {
        uint64_t rawCls = R8(classlist + i*8);
        uint64_t cls = low(rawCls);
        uint64_t ro = low(R8(cls + 32));
        printf("== %s\n", C(R4(ro + 24)));
        uint64_t m1 = low(R8(ro + 32));
        if (m1) dumplist(m1, "methods");
        uint64_t pp = low(R8(ro + 64));
        if (pp) {
            uint32_t count = R4(pp + 4);
            printf("  [props]\n");
            for (uint32_t k = 0; k < count && k < 80; k++) {
                uint64_t e = pp + 8 + k * 8;
                int32_t d = R4s(e);
                printf("     %s\n", C(low(R8(e + d))));
            }
        }
        // metaclass methods
        uint64_t meta = low(R8(cls));
        if (meta && meta < L) {
            uint64_t mro = low(R8(meta + 32));
            uint64_t m2 = low(R8(mro + 32));
            if (m2) dumplist(m2, "classmethods");
        }
    }
    return 0;
}
