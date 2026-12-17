#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint32_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
static uint64_t FixPtr(uint64_t raw) {   // raw stored value -> vm address inside this file (rebased) or 0 for bind
    uint64_t next = raw & 0x7ff; uint64_t bind = (raw >> 62) & 1; uint64_t auth = (raw >> 63) & 1;
    if (bind) { if (auth) return 0; if (raw >> 51) return 0; return raw & 0xfffffffffffULL; }
    if (auth) return 0;
    uint64_t t = raw & 0xfffffffffffULL;
    return (t >= 0x4000 && t < L) ? t : 0;
}
static uint64_t P(uint64_t vm) { return FixPtr(R8(vm)); }
int main(int argc, char **argv) {
    @autoreleasepool {
        D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
        B = D.bytes; L = D.length;
        uint64_t classlist = 0x1d3e8;
        for (int i = 0; i < 8; i++) {
            uint64_t rawCls = R8(classlist + i*8);
            uint64_t cls = rawCls & 0xfffffffffffULL;
            uint64_t dataRaw = R8(cls + 32);
            uint64_t ro = dataRaw & 0xfffffffffffULL;
            printf("== %s  (cls=%llx ro=%llx)\n", C(R4(ro + 24)), cls, ro);
            uint64_t mptr = P(ro + 32);
            if (mptr && mptr + 8 < L) {
                uint32_t flags = R4(mptr), count = R4(mptr + 4);
                printf("  methods flags=%x count=%u\n", flags, count);
                for (uint32_t k = 0; k < count; k++) {
                    uint64_t e = mptr + 8 + k * 12;
                    int32_t d0 = R4s(e);
                    uint64_t sel = e + d0;
                    uint64_t nmRaw = R8(sel);
                    uint64_t nm = FixPtr(nmRaw);
                    printf("    - %s\n", nm ? C(nm) : "<bind>");
                }
            }
            uint64_t ip = P(ro + 48);
            if (ip && ip + 8 < L) {
                uint32_t count = R4(ip + 4);
                printf("  ivars count=%u\n", count);
                for (uint32_t k = 0; k < count && k < 64; k++) {
                    uint64_t e = ip + 8 + k * 24;
                    printf("    %s : %s\n", C(R4(e)), C(R4(e + 4)));
                }
            }
            uint64_t pp = P(ro + 64);
            if (pp && pp + 8 < L) {
                uint32_t count = R4(pp + 4);
                printf("  props count=%u\n", count);
                for (uint32_t k = 0; k < count && k < 64; k++) {
                    uint64_t e = pp + 8 + k * 8;
                    int32_t d0 = R4s(e);
                    uint64_t nm = FixPtr(R8(e + d0));
                    printf("    %s\n", nm ? C(nm) : "<bind>");
                }
            }
        }
    }
    return 0;
}
