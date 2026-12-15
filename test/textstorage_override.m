/* Which NSTextStorage does a program that links the real AppKit get when our dylib is put in front (DYLD_INSERT_LIBRARIES)? Prints the image of the class and runs one edit. */
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
@interface D : NSObject <NSTextStorageDelegate> @end
@implementation D
- (void)textStorage:(NSTextStorage *)t didProcessEditing:(NSTextStorageEditActions)m range:(NSRange)r changeInLength:(NSInteger)d { printf("did mask=%lu range=%s delta=%ld\n", (unsigned long)m, NSStringFromRange(r).UTF8String, (long)d); }
@end
int main(void)
{
    @autoreleasepool {
        NSTextStorage *t = [[NSTextStorage alloc] initWithString:@"hello"];
        const char *img = class_getImageName([t class]); const char *img2 = class_getImageName([NSTextStorage class]);
        printf("instance class %s, image %s\n", class_getName([t class]), img && strstr(img, "libtextstorage") ? "OURS" : (img ? img : "none"));
        printf("NSTextStorage image %s\n", img2 && strstr(img2, "libtextstorage") ? "OURS" : (img2 ? img2 : "none"));
        D *d = [D new]; t.delegate = d; [t replaceCharactersInRange:NSMakeRange(0, 1) withString:@"HH"];
        printf("string %s\n", t.string.UTF8String);
    }
    return 0;
}
