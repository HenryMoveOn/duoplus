#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef struct { uint32_t magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved; } mach_header_64;

int main(int argc, char **argv) {
    if (argc < 3) return 1;
    FILE *f = fopen(argv[1], "rb");
    fseek(f, 0, SEEK_END); long sz = ftell(f); fseek(f, 0, SEEK_SET);
    uint8_t *buf = malloc(sz); fread(buf, 1, sz, f); fclose(f);
    mach_header_64 *mh = (mach_header_64 *)buf;
    if (mh->magic != 0xfeedfacf) { printf("not thin macho64 magic %x\n", mh->magic); return 2; }
    uint64_t vmaddr = strtoull(argv[2], 0, 16);
    int count = argc > 3 ? atoi(argv[3]) : 64;
    uint8_t *p = buf + sizeof(mach_header_64);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        uint32_t cmd = *(uint32_t *)p, cmdsize = *(uint32_t *)(p + 4);
        if (cmd == 0x19) { // LC_SEGMENT_64
            char *segname = (char *)(p + 8);
            uint64_t vm = *(uint64_t *)(p + 24), vmsize = *(uint64_t *)(p + 32), fo = *(uint64_t *)(p + 40), fs = *(uint64_t *)(p + 48);
            if (strcmp(segname, "__TEXT") == 0) {
                printf("TEXT vm=%llx vmsize=%llx fileoff=%llx filesize=%llx\n", vm, vmsize, fo, fs);
                if (vmaddr >= vm && vmaddr < vm + vmsize) {
                    long off = fo + (vmaddr - vm);
                    printf("offset=%ld (%lx)\n", off, off);
                    for (int k = 0; k < count; k += 4) {
                        uint32_t w = *(uint32_t *)(buf + off + k);
                        printf("%08x: %08x\n", (unsigned)(vmaddr + k), w);
                    }
                    return 0;
                }
            }
        }
        p += cmdsize;
    }
    printf("addr not found\n");
    return 3;
}
