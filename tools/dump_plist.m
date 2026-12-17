#import <Foundation/Foundation.h>

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) return 1;
        NSData *data = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
        if (!data) { fprintf(stderr, "cannot read\n"); return 1; }
        NSError *err = nil;
        id obj = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:&err];
        if (!obj) { fprintf(stderr, "%s\n", err.description.UTF8String); return 1; }
        NSData *xml = [NSPropertyListSerialization dataWithPropertyList:obj format:NSPropertyListXMLFormat_v1_0 options:0 error:&err];
        if (!xml) { fprintf(stderr, "%s\n", err.description.UTF8String); return 1; }
        fwrite(xml.bytes, 1, xml.length, stdout);
    }
    return 0;
}
