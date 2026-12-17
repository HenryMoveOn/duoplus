#import <Foundation/Foundation.h>
#import <mach-o/loader.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    uint8_t *b = (uint8_t *)d.bytes;
    uint64_t off = strtoull(argv[2], 0, 0);
    uint64_t cur = off;
    for (int i = 0; i < 12; i++) {
        uint64_t raw = *(uint64_t *)(b + cur);
        uint64_t next = raw & 0x7ff;
        uint64_t bind = (raw >> 62) & 1, auth = (raw >> 63) & 1;
        uint32_t ordinal = raw & 0xffff;
        printf("%06llx raw=%016llx next=%llu bind=%llu auth=%llu ordinal=%u strOff=%u\n", cur, raw, next, bind, auth, ordinal, ordinal);
        if (!next) break;
        cur += next;
    }
    return 0;
}
