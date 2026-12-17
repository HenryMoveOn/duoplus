#import <Foundation/Foundation.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    const char *b = d.bytes;
    for (int i = 2; i < argc; i++) {
        uint64_t off = strtoull(argv[i], 0, 0);
        printf("%06llx: %s\n", off, off < d.length ? b + off : "<oob>");
    }
    return 0;
}
