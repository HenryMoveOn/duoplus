#import <Foundation/Foundation.h>
int main(int argc, char **argv) {
    NSData *d = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    id p = [NSPropertyListSerialization propertyListWithData:d options:0 format:NULL error:NULL];
    NSData *out = [NSPropertyListSerialization dataWithPropertyList:p format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
    fwrite(out.bytes, 1, out.length, stdout);
    return 0;
}
