#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static uint64_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t ro = 0x20180;
    printf("ro+24 = %llx\n", R8(ro + 24));
    printf("ro+32 = %llx\n", R8(ro + 32));
    printf("ro+32 low = %llx\n", R8(ro + 32) & 0xfffffffffffULL);
    uint64_t m = 0x15708;
    printf("m+4=%x m+8=%llx\n", R4(m + 4), R8(m + 8));
    return 0;
}
