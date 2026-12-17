#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t cls = 0x22618;
    uint64_t ro = R8(cls + 32) & 0xfffffffffffULL;
    printf("ro=%llx ro+32=%016llx\n", ro, R8(ro + 32));
    printf("ro+32 & mask = %llx\n", R8(ro+32) & 0xfffffffffffULL);
    return 0;
}
