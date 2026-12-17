#import <Foundation/Foundation.h>
#import <mach-o/loader.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    uint8_t *b = (uint8_t *)d.bytes;
    struct mach_header_64 *mh = (struct mach_header_64 *)b;
    uint64_t cur = sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        struct load_command *lc = (struct load_command *)(b + cur);
        if (lc->cmd == 0x80000034) {
            struct linkedit_data_command *ld = (struct linkedit_data_command *)lc;
            printf("dataoff=%x datasize=%x\n", ld->dataoff, ld->datasize);
            uint32_t *h = (uint32_t *)(b + ld->dataoff);
            printf("hdr: %u %u %u %u %u %u %u\n", h[0], h[1], h[2], h[3], h[4], h[5], h[6]);
            uint8_t *starts = b + ld->dataoff + h[1];
            uint32_t *si = (uint32_t *)starts;
            printf("seg_count=%u offs: %u %u %u ...\n", si[0], si[1], si[2], si[3]);
            uint8_t *seg = starts + si[1];
            for (int k = 0; k < 32; k++) printf("%02x ", seg[k]);
            printf("\n");
        }
        cur += lc->cmdsize;
    }
    return 0;
}
