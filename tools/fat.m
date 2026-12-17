#import <Foundation/Foundation.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    const uint8_t *b = d.bytes;
    uint32_t n = ntohl(*(const uint32_t *)(b + 4));
    for (uint32_t i = 0; i < n; i++) {
        const uint8_t *a = b + 8 + i * 20;
        uint32_t cputype = ntohl(*(const uint32_t *)a), off = ntohl(*(const uint32_t *)(a + 8)), size = ntohl(*(const uint32_t *)(a + 12));
        printf("arch %u cputype=%x off=%x size=%x\n", i, cputype, off, size);
        if (i == 1 && argc > 2) { NSData *s = [d subdataWithRange:NSMakeRange(off, size)]; [s writeToFile:[NSString stringWithUTF8String:argv[2]] atomically:YES]; }
    }
    return 0;
}
