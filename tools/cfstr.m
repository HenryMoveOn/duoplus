#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t low(uint64_t raw) { return raw & 0x7FFFFFFFFFFFULL; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t start = 0x1c7c8, size = 0xc20;
    for (uint64_t p = start; p + 8 <= start + size; p += 8) {
        uint64_t raw = R8(p);
        if (raw >> 62 == 0 && raw) {
            uint64_t vm = low(raw);
            printf("%06llx -> %06llx ", p, vm);
            if (vm < L) {
                // CFString struct: isa, flags, cstr ptr, len
                uint32_t len = R4(vm + 16);
                uint64_t cp = low(R8(vm + 8));
                printf("len=%u : %.*s\n", len, len > 200 ? 200 : len, cp < L ? (const char *)(B + cp) : "?");
            } else printf("\n");
        }
    }
    return 0;
}
