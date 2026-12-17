#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    // args: list of classlist indices whose ivarlist known
    uint64_t lists[] = {0x20210, 0x20a00};
    for (int l = 0; l < 2; l++) {
        uint64_t ip = lists[l];
        uint32_t count = R4(ip + 4);
        printf("list @%llx count=%u\n", ip, count);
        for (uint32_t k = 0; k < count; k++) {
            uint64_t e = ip + 8 + k * 32;
            uint32_t nm = R4(e), ty = R4(e + 8);
            uint64_t off = *(uint64_t *)(B + e + 16) & 0xffffffff;
            printf("   %-26s %-12s @%llu\n", C(nm), C(ty), off);
        }
    }
    return 0;
}
