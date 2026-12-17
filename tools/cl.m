#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static int32_t R4s(uint64_t a) { return (a + 4 <= L) ? *(const int32_t *)(B + a) : 0; }
// Kind: 0 plain rebase (43-bit), 1 auth rebase (32-bit), 2 bind, 3 other
static int kind(uint64_t raw) { return (int)(raw >> 62); }
static uint64_t target(uint64_t raw) { int k = kind(raw); if (k == 0) return raw & 0x7FFFFFFFFFFFULL; if (k == 1) return raw & 0xFFFFFFFF; return 0; }
static void dumpTable(uint64_t slot, uint64_t *out, int max) {
    int n = 0;
    uint64_t raw = R8(slot);
    while (raw && n < max) {
        uint64_t t = target(raw); if (!t) break;
        out[n++] = t;
        int k = kind(raw);
        if (k == 0) { uint64_t next = (raw >> 51) & 0xFFF; if (!next) break; slot += next * 8; raw = R8(slot); }
        else if (k == 1) { slot += 8; raw = R8(slot); }
        else break;
    }
    for (int i = n; i < max; i++) out[i] = 0;
    (void)out; (void)slot;
}
int main(int argc, char **argv) {
    @autoreleasepool {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t slot = strtoull(argv[2], 0, 0);
    uint64_t out[512];
    int n = 0; uint64_t raw = R8(slot);
    while (raw && n < 512) {
        int k = kind(raw);
        uint64_t t = target(raw);
        if (!t) break;
        out[n++] = t;
        if (k == 0) { uint64_t next = (raw >> 51) & 0xFFF; if (!next) break; slot += next * 8; raw = R8(slot); }
        else if (k == 1) { slot += 8; raw = R8(slot); }
        else break;
    }
    printf("count=%d\n", n);
    for (int i = 0; i < n && i < atoi(argv[3]); i++) {
        uint64_t vm = out[i];
        if (vm >= L) { printf("[%d] oob %llx\n", i, vm); continue; }
        // Is it a char* or an object struct? try CFObject/string
        const char *s = (const char *)(B + vm);
        int printable = 1; int len = 0;
        for (; len < 160 && vm + len < L && s[len]; len++) if ((unsigned char)s[len] < 0x20 || (unsigned char)s[len] > 0x7e) printable = 0;
        if (printable && len > 0 && len < 150) printf("[%d] %06llx str(%d) \"%s\"\n", i, vm, len, s);
        else printf("[%d] %06llx raw %08x %08x\n", i, vm, (unsigned)R4(vm), (unsigned)R4(vm + 4));
    }
    }
    return 0;
}
