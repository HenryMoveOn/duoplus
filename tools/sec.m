#import <Foundation/Foundation.h>
#import <mach-o/loader.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    const uint8_t *b = d.bytes;
    struct mach_header_64 *mh = (struct mach_header_64 *)b;
    uint64_t cur = sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        struct load_command *lc = (struct load_command *)(b + cur);
        if (lc->cmd == LC_SEGMENT_64) {
            struct segment_command_64 *seg = (struct segment_command_64 *)lc;
            printf("SEG %s vm=%llx off=%llx size=%llx\n", seg->segname, seg->vmaddr, seg->fileoff, seg->filesize);
            struct section_64 *ss = (struct section_64 *)(seg + 1);
            for (uint32_t s = 0; s < seg->nsects; s++) {
                printf("   %s.%s addr=%llx size=%llx off=%x\n", seg->segname, ss[s].sectname, ss[s].addr, ss[s].size, ss[s].offset);
            }
        }
        cur += lc->cmdsize;
    }
    return 0;
}
