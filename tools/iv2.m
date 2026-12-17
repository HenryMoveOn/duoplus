#import <Foundation/Foundation.h>
static NSData *D; static const uint8_t *B; static uint64_t L;
static const char *C(uint64_t vm) { return (vm < L) ? (const char *)(B + vm) : "<oob>"; }
static uint64_t R8(uint64_t a) { return (a + 8 <= L) ? *(const uint64_t *)(B + a) : 0; }
static uint32_t R4(uint64_t a) { return (a + 4 <= L) ? *(const uint32_t *)(B + a) : 0; }
static uint64_t Fix(uint64_t raw) { // raw pointer slot value -> vm
    return raw & 0xfffffffffffULL;
}
int main(int argc, char **argv) {
    D = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    B = D.bytes; L = D.length;
    uint64_t classlist = 0x1d3e8;
    for (int i = 0; i < 8; i++) {
        uint64_t cls = R8(classlist + i*8) & 0xfffffffffffULL;
        uint64_t ro = R8(cls + 32) & 0xfffffffffffULL;
        // read ivars pointer as raw slot value
        uint64_t rawIv = R8(ro + 48);
        uint64_t ip = Fix(rawIv);
        printf("== %s: ro=%llx rawIv=%016llx ip=%llx\n", C(R4(ro + 24)), ro, rawIv, ip);
        if (!ip) continue;
        uint32_t flags = R4(ip), count = R4(ip + 4);
        printf("   count=%u flags=%u\n", count, flags);
        for (uint32_t k = 0; k < count && k < 40; k++) {
            uint64_t e = ip + 8 + k * 24;
            uint32_t nmRaw = R4(e), tyRaw = R4(e + 4);
            uint64_t nm = Fix(R8(e)) ; // careful: first field is 4-byte offset from e
            (void)nm;
            int32_t off0 = *(int32_t *)(B + e);
            uint64_t nameVm = (e + off0) < L ? e + off0 : 0;
            uint64_t nm2 = Fix(R8(e));  // wrong if off0...
            printf("   k=%d e=%llx off0=%d nmVm=%llx nmViaOff=%s ty=%s\n", k, e, off0, nm2, nameVm ? C(Fix(R8(nameVm))) : "?", C(tyRaw));
        }
    }
    return 0;
}
