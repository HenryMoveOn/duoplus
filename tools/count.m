#import <Foundation/Foundation.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    uint8_t *b = (uint8_t *)d.bytes;
    uint64_t off = strtoull(argv[2], 0, 0);
    uint64_t size = strtoull(argv[3], 0, 0);
    int n = 0; uint64_t last = 0;
    for (uint64_t i = off; i < off + size; i += 8) { uint64_t raw = *(uint64_t *)(b + i); uint64_t next = raw & 0x7ff; if (i != off && (raw >> 51) != 0) { } n++; }
    printf("slots=%d\n", n);
    return 0;
}
