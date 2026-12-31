/* NSFontDescriptor over CTFontDescriptor (compiled without ARC, see NSFont.m). */
#if __has_feature(objc_arc)
#error compile with -fno-objc-arc
#endif
#import "NSFont.h"

extern void _CFRuntimeBridgeClasses(CFTypeID type, const char *className);

#define CTD ((CTFontDescriptorRef)self)
static NSFontDescriptor *Own(CTFontDescriptorRef d) { return (NSFontDescriptor *)[(id)d autorelease]; }

@implementation NSFontDescriptor
+ (void)load { _CFRuntimeBridgeClasses(CTFontDescriptorGetTypeID(), "NSCTFontDescriptor"); }
+ (BOOL)supportsSecureCoding { return YES; }
+ (NSFontDescriptor *)fontDescriptorWithFontAttributes:(NSDictionary *)attributes {
    return Own(CTFontDescriptorCreateWithAttributes((CFDictionaryRef)(attributes ?: @{})));
}
+ (NSFontDescriptor *)fontDescriptorWithName:(NSString *)name size:(CGFloat)size {
    return [self fontDescriptorWithFontAttributes:@{ (id)kCTFontNameAttribute: name, (id)kCTFontSizeAttribute: @(size) }];
}
- (NSDictionary *)fontAttributes { return [(id)CTFontDescriptorCopyAttributes(CTD) autorelease]; }
- (id)objectForKey:(NSString *)key { return [(id)CTFontDescriptorCopyAttribute(CTD, (CFStringRef)key) autorelease]; }
- (NSString *)postscriptName { return [self objectForKey:(id)kCTFontNameAttribute]; }
- (CGFloat)pointSize { return [[[self fontAttributes] objectForKey:(id)kCTFontSizeAttribute] doubleValue]; }
- (uint32_t)symbolicTraits { return 0xffffbfff & [[[self objectForKey:(id)kCTFontTraitsAttribute] objectForKey:(id)kCTFontSymbolicTrait] unsignedIntValue]; }
- (NSAffineTransform *)matrix {
    NSData *m = [[self fontAttributes] objectForKey:(id)kCTFontMatrixAttribute];
    if ([m length] != sizeof(CGAffineTransform)) return nil;
    const CGAffineTransform *a = [m bytes];
    NSAffineTransform *t = [NSAffineTransform transform];
    NSAffineTransformStruct s = { a->a, a->b, a->c, a->d, a->tx, a->ty };
    [t setTransformStruct:s];
    return t;
}
- (NSFontDescriptor *)fontDescriptorByAddingAttributes:(NSDictionary *)attributes {
    return Own(CTFontDescriptorCreateCopyWithAttributes(CTD, (CFDictionaryRef)attributes));
}
- (NSFontDescriptor *)fontDescriptorWithSymbolicTraits:(uint32_t)traits {
    CTFontDescriptorRef d = CTFontDescriptorCreateCopyWithSymbolicTraits(CTD, traits, 0xffffffff);
    return d ? Own(d) : nil;
}
- (NSFontDescriptor *)fontDescriptorWithSize:(CGFloat)size { return [self fontDescriptorByAddingAttributes:@{ (id)kCTFontSizeAttribute: @(size) }]; }
/* a new family or face replaces the name */
- (NSFontDescriptor *)without:(CFStringRef)key adding:(NSString *)value {
    NSMutableDictionary *a = [[[self fontAttributes] mutableCopy] autorelease];
    [a removeObjectForKey:(id)kCTFontNameAttribute];
    [a setObject:value forKey:(id)key];
    return [NSFontDescriptor fontDescriptorWithFontAttributes:a];
}
- (NSFontDescriptor *)fontDescriptorWithFace:(NSString *)face { return [self without:kCTFontStyleNameAttribute adding:face]; }
- (NSFontDescriptor *)fontDescriptorWithFamily:(NSString *)family { return [self without:kCTFontFamilyNameAttribute adding:family]; }
- (NSArray *)matchingFontDescriptorsWithMandatoryKeys:(NSSet *)keys {
    return [(id)CTFontDescriptorCreateMatchingFontDescriptors(CTD, (CFSetRef)keys) autorelease] ?: @[];
}
- (id)copyWithZone:(NSZone *)zone { return [self retain]; }
- (Class)classForCoder { return [NSFontDescriptor class]; }
- (void)encodeWithCoder:(NSCoder *)coder { [coder encodeObject:[self fontAttributes] forKey:@"NSFontDescriptorAttributes"]; }
- (id)initWithCoder:(NSCoder *)coder {
    NSSet *classes = [NSSet setWithObjects:[NSDictionary class], [NSString class], [NSNumber class], [NSArray class], [NSData class], nil];
    NSDictionary *a = [coder decodeObjectOfClasses:classes forKey:@"NSFontDescriptorAttributes"];
    [self release];
    return [[NSFontDescriptor fontDescriptorWithFontAttributes:a] retain];
}
@end

@implementation UIFontDescriptor
@end

@interface NSCTFontDescriptor : UIFontDescriptor
@end
@implementation NSCTFontDescriptor
- (id)retain { return (id)CFRetain(self); }
- (oneway void)release { CFRelease(self); }
- (NSUInteger)retainCount { return CFGetRetainCount(self); }
- (BOOL)_tryRetain { CFRetain(self); return YES; }
- (BOOL)_isDeallocating { return NO; }
- (NSUInteger)_cfTypeID { return CTFontDescriptorGetTypeID(); }
- (BOOL)isEqual:(id)other { return other == self || (other && CFGetTypeID(other) == CTFontDescriptorGetTypeID() && CFEqual(self, other)); }
- (NSUInteger)hash { return CFHash(self); }
- (void)dealloc { if (0) [super dealloc]; }
@end
