#import <Foundation/Foundation.h>
#import <mach-o/loader.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    const uint8_t *p = d.bytes;
    struct mach_header_64 *mh = (struct mach_header_64 *)p;
    uint64_t cur = sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        struct load_command *lc = (struct load_command *)(p + cur);
        if (lc->cmd == LC_SEGMENT_64) {
            struct segment_command_64 *seg = (struct segment_command_64 *)lc;
            printf("SEG %s vm=%llx off=%llx size=%llx nsects=%u\n", seg->segname, seg->vmaddr, seg->fileoff, seg->filesize, seg->nsects);
            struct section_64 *secs = (struct section_64 *)(seg + 1);
            for (uint32_t s = 0; s < seg->nsects; s++) printf("   %s addr=%llx size=%llx off=%u\n", secs[s].sectname, secs[s].addr, secs[s].size, secs[s].offset);
        }
        cur += lc->cmdsize;
    }
    return 0;
}
