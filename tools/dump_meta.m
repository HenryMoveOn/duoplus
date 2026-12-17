// Dump ObjC metadata of a 64-bit Mach-O that uses arm64e chained fixups.
// Usage: dump_meta <file>
#import <Foundation/Foundation.h>
#import <mach-o/loader.h>

static NSData *gData;
static uint64_t gTextVm, gTextOff;
static const uint8_t *gBase;
static NSMutableDictionary *gFix; // vm -> absolute target vm

static uint64_t offFor(uint64_t vm) { return vm - gTextVm + gTextOff; }
static const uint8_t *bytesAt(uint64_t vm) { if (vm < gTextVm) return NULL; uint64_t o = offFor(vm); if (o >= gData.length) return NULL; return gBase + o; }
static uint64_t rawU64(uint64_t vm) { const uint8_t *b = bytesAt(vm); return b ? *(const uint64_t *)b : 0; }
static uint32_t rawU32(uint64_t vm) { const uint8_t *b = bytesAt(vm); return b ? *(const uint32_t *)b : 0; }
static uint64_t P(uint64_t vm) { NSNumber *n = gFix[@(vm)]; return n ? [n unsignedLongLongValue] : rawU64(vm); }
static const char *cstr(uint64_t vm) { const uint8_t *b = bytesAt(vm); return b ? (const char *)b : "<oob>"; }

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) return 1;
        gData = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
        gBase = gData.bytes;
        gFix = [NSMutableDictionary dictionary];
        struct mach_header_64 *mh = (struct mach_header_64 *)gBase;
        uint64_t cur = sizeof(struct mach_header_64);
        struct linkedit_data_command *fc = NULL;
        NSMutableDictionary *sect = [NSMutableDictionary dictionary];
        for (uint32_t i = 0; i < mh->ncmds; i++) {
            struct load_command *lc = (struct load_command *)(gBase + cur);
            cur += lc->cmdsize;
            if (lc->cmd == LC_SEGMENT_64) {
                struct segment_command_64 *seg = (struct segment_command_64 *)lc;
                if (strcmp(seg->segname, "__TEXT") == 0) { gTextVm = seg->vmaddr; gTextOff = seg->fileoff; }
                struct section_64 *ss = (struct section_64 *)(seg + 1);
                for (uint32_t s = 0; s < seg->nsects; s++) {
                    char nm[17]; memcpy(nm, ss[s].sectname, 16); nm[16] = 0;
                    sect[[NSString stringWithUTF8String:nm]] = @[@(ss[s].addr), @(ss[s].size), @(ss[s].offset)];
                }
            } else if (lc->cmd == 0x80000034) {
                fc = (struct linkedit_data_command *)lc;
            }
        }
        if (!fc) { fprintf(stderr, "no chained fixups\n"); return 1; }
        uint32_t hdr[7];
        memcpy(hdr, gBase + fc->dataoff, sizeof(hdr));
        uint32_t starts_offset = hdr[1], imports_offset = hdr[2], imports_count = hdr[4], imports_format = hdr[5];
        printf("fixups ver=%u starts=%u imports=%u count=%u fmt=%u\n", hdr[0], starts_offset, imports_offset, imports_count, imports_format);
        const uint8_t *starts = gBase + fc->dataoff + starts_offset;
        uint32_t segCount = *(const uint32_t *)starts;
        const uint32_t *segOffs = (const uint32_t *)(starts + 4);
        // collect imports (lib ordinals) - only need pointer target 0 for binds
        int segIdx = 0;
        cur = sizeof(struct mach_header_64);
        for (uint32_t i = 0; i < mh->ncmds; i++) {
            struct load_command *lc = (struct load_command *)(gBase + cur);
            cur += lc->cmdsize;
            if (lc->cmd != LC_SEGMENT_64) continue;
            struct segment_command_64 *seg = (struct segment_command_64 *)lc;
            if (segIdx < (int)segCount && segOffs[segIdx]) {
                const uint8_t *si = starts + segOffs[segIdx];
                uint32_t pageSize = *(const uint16_t *)(si + 4);
                uint16_t ptrFmt = *(const uint16_t *)(si + 6);
                uint64_t segOffset = *(const uint64_t *)(si + 8);
                uint32_t maxValid = *(const uint32_t *)(si + 16);
                uint16_t pageCount = *(const uint16_t *)(si + 20);
                const uint16_t *pageStart = (const uint16_t *)(si + 22);
                (void)maxValid;
                printf("seg %s fmt=%u pageSize=%u pages=%u segOff=%llx\n", seg->segname, ptrFmt, pageSize, pageCount, segOffset);
                uint64_t base = seg->vmaddr;
                for (uint32_t p = 0; p < pageCount; p++) {
                    uint16_t st = pageStart[p];
                    if (st == 0xFFFF) continue;
                    uint32_t chainOff = st;
                    while (1) {
                        uint64_t vm = base + (uint64_t)p * pageSize + chainOff;
                        uint64_t raw = rawU64(vm);
                        uint64_t next = (raw >> 51) & 0x7ff;
                        uint64_t target = (raw & ((1ULL << 43) - 1));
                        uint64_t auth = (raw >> 63) & 1;
                        uint64_t bind = (raw >> 62) & 1;
                        fprintf(stderr, "chain vm=%llx chainOff=%u raw=%016llx next=%llu bind=%llu auth=%llu\n", vm, chainOff, raw, next, bind, auth);
                        if (bind) {
                            gFix[@(vm)] = @(0);
                        } else {
                            uint64_t tv = (ptrFmt == 1) ? target : (gTextVm + target);
                            gFix[@(vm)] = @(tv);
                        }
                        (void)auth;
                        if (next == 0) break;
                        chainOff += next;
                        if (chainOff >= pageSize) break;
                    }
                }
            }
            segIdx++;
        }
        printf("fixed %lu\n", (unsigned long)gFix.count);
        NSArray *cl = sect[@"__objc_classlist"];
        uint64_t classListAddr = [cl[0] unsignedLongLongValue], classListSize = [cl[1] unsignedLongLongValue];
        for (uint64_t off = 0; off + 8 <= classListSize; off += 8) {
            uint64_t clsVm = P(classListAddr + off) & ~7ULL;
            uint64_t data = P(clsVm + 32);
            uint64_t ro = data & ~7ULL;
            printf("\n=== %s\n", cstr(rawU32(ro + 24)));
            uint64_t mptr = P(ro + 32);
            if (mptr) {
                uint32_t n = rawU32(mptr + 4);
                for (uint32_t k = 0; k < n; k++) {
                    uint64_t m = mptr + 8 + k * 12;
                    int64_t d = (int64_t)(int32_t)rawU32(m);
                    uint64_t selref = m + d;
                    uint64_t nm = P(selref) & 0xffffffffULL;
                    printf("  - %s\n", cstr(nm));
                }
            }
            uint64_t ip = P(ro + 48);
            if (ip) {
                uint32_t n = rawU32(ip + 4);
                for (uint32_t k = 0; k < n; k++) {
                    uint64_t iv = ip + 8 + k * 24;
                    printf("  ivar %s : %s\n", cstr(rawU32(iv)), cstr(rawU32(iv + 4)));
                }
            }
        }
    }
    return 0;
}
