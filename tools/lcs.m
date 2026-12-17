#import <Foundation/Foundation.h>
#import <mach-o/loader.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    struct mach_header_64 *mh = (struct mach_header_64 *)d.bytes;
    uint64_t cur = sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        struct load_command *lc = (struct load_command *)((uint8_t *)d.bytes + cur);
        printf("cmd %x size %u\n", lc->cmd, lc->cmdsize);
        cur += lc->cmdsize;
    }
    return 0;
}
