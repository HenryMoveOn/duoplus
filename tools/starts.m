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
            uint8_t *fix = b + ld->dataoff;
            uint32_t *h = (uint32_t *)fix;
            uint8_t *starts = fix + h[1];
            uint32_t *si = (uint32_t *)starts;
            printf("seg_count=%u\n", si[0]);
            for (uint32_t s = 1; s <= si[0]; s++) {
                if (!si[s]) continue;
                uint8_t *seg = starts + si[s];
                printf("seg %u: ", s);
                for (int k = 0; k < 24; k++) printf("%02x ", seg[k]);
                uint32_t size = *(uint32_t *)seg;
                uint16_t pageSize = *(uint16_t *)(seg + 4);
                uint16_t fmt = *(uint16_t *)(seg + 6);
                uint64_t segOffset = *(uint64_t *)(seg + 8);
                uint32_t maxValid = *(uint32_t *)(seg + 16);
                uint16_t pageCount = *(uint16_t *)(seg + 20);
                printf("\n size=%u pageSize=%u fmt=%u segOff=%llx maxValid=%u pageCount=%u", size, pageSize, fmt, segOffset, maxValid, pageCount);
                uint16_t *ps = (uint16_t *)(seg + 22);
                for (int k = 0; k < pageCount && k < 8; k++) printf(" start[%d]=%u", k, ps[k]);
                printf("\n");
            }
        }
        cur += lc->cmdsize;
    }
    return 0;
}
