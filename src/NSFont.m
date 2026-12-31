/* NSFont over CTFont.  Behaviour measured on macOS 26.7.2 with test/font_probe.m.  This file is compiled without ARC: the
 * objects are CF objects, so retain and release go to CoreFoundation. */
#if __has_feature(objc_arc)
#error compile with -fno-objc-arc
#endif
#import "NSFont.h"
#import <objc/runtime.h>

extern void _CFRuntimeBridgeClasses(CFTypeID type, const char *className);

#define CT ((CTFontRef)self)
static NSString *const kUsage = @"NSCTFontUIUsageAttribute";

/* NSFont's name for each system font usage */
static struct { CGFloat weight; NSString *usage, *name, *mono; int archiveFlags; } Weights[] = {
    { -0.8, @"CTFontUltraLightUsage", @".AppleSystemUIFontUltraLight", @"UltraLight", 5136 },
    { -0.6, @"CTFontThinUsage", @".AppleSystemUIFontThin", @"Thin", 5392 },
    { -0.4, @"CTFontLightUsage", @".AppleSystemUIFontLight", @"Light", 5648 },
    { 0.0, @"CTFontRegularUsage", @".AppleSystemUIFont", @"Regular", 1040 },
    { 0.23, @"CTFontMediumUsage", @".AppleSystemUIFontMedium", @"Medium", 5904 },
    { 0.3, @"CTFontDemiUsage", @".AppleSystemUIFontDemi", @"Semibold", 6160 },
    { 0.4, @"CTFontBoldUsage", @".AppleSystemUIFontBold", @"Bold", 3344 },
    { 0.56, @"CTFontHeavyUsage", @".AppleSystemUIFontHeavy", @"Heavy", 6416 },
    { 0.62, @"CTFontBlackUsage", @".AppleSystemUIFontBlack", @"Black", 6672 },
};
enum { nWeights = sizeof Weights / sizeof Weights[0] };

/* the weight used for a requested one: the first that is not lighter */
static int WeightIndex(CGFloat w) {
    for (int i = 0; i < nWeights - 1; i++) if (w <= Weights[i].weight + 0.001) return i;
    return nWeights - 1;
}

/* one object for one request, as Apple answers */
static NSFont *Cached(NSString *key, CTFontRef (^make)(void)) {
    static NSMutableDictionary *cache; static NSLock *lock; static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary new]; lock = [NSLock new]; });
    [lock lock];
    NSFont *f = [cache objectForKey:key];
    if (!f) { CTFontRef r = make(); if (r) { [cache setObject:(id)r forKey:key]; CFRelease(r); f = (NSFont *)r; } }
    [[f retain] autorelease];
    [lock unlock];
    return f;
}

static CTFontRef CreateUsage(NSString *usage, CGFloat size) {
    CTFontDescriptorRef d = CTFontDescriptorCreateWithAttributes((CFDictionaryRef)@{kUsage: usage, (id)kCTFontSizeAttribute: @(size)});
    CTFontRef f = CTFontCreateWithFontDescriptor(d, 0, NULL);
    CFRelease(d);
    return f;
}

static NSFont *UsageFont(NSString *usage, CGFloat size) {
    return Cached([NSString stringWithFormat:@"u %@ %.17g", usage, size], ^{ return CreateUsage(usage, size); });
}

static BOOL Named(CTFontRef f, NSString *name) {
    CFStringRef n[3] = { CTFontCopyPostScriptName(f), CTFontCopyFullName(f), CTFontCopyFamilyName(f) };
    BOOL found = NO;
    for (int i = 0; i < 3; i++) if (n[i]) { if ([(NSString *)n[i] caseInsensitiveCompare:name] == NSOrderedSame) found = YES; CFRelease(n[i]); }
    return found;
}

static id CopyAttribute(CTFontRef f, CFStringRef key) {
    CTFontDescriptorRef d = CTFontCopyFontDescriptor(f);
    id v = (id)CTFontDescriptorCopyAttribute(d, key);
    CFRelease(d);
    return [v autorelease];
}

@interface NSObject (NSFontContext)
- (CGContextRef)CGContext;
@end
typedef NSObject NSFontContext;
extern void CGContextSetFontRenderingStyle(CGContextRef, uint32_t) __attribute__((weak_import));
extern uint32_t CGContextGetFontAntialiasingStyle(CGContextRef) __attribute__((weak_import));
extern bool CGContextGetShouldSmoothFonts(CGContextRef) __attribute__((weak_import));

@implementation NSFont

+ (void)load { _CFRuntimeBridgeClasses(CTFontGetTypeID(), "NSCTFont"); }
+ (BOOL)supportsSecureCoding { return YES; }

+ (NSFont *)fontWithName:(NSString *)name size:(CGFloat)size {
    if (!name) return nil;
    if (size <= 0) size = 12;
    for (int i = 0; i < nWeights; i++) if ([name isEqualToString:Weights[i].name]) return UsageFont(Weights[i].usage, size);
    return Cached([NSString stringWithFormat:@"n %@ %.17g", name, size], ^CTFontRef {
        CTFontRef f = CTFontCreateWithName((CFStringRef)name, size, NULL);
        if (f && !Named(f, name)) { CFRelease(f); return NULL; }
        return f;
    });
}

+ (NSFont *)fontWithName:(NSString *)name matrix:(const CGFloat *)m {
    CGAffineTransform t = CGAffineTransformMake(m[0], m[1], m[2], m[3], m[4], m[5]);
    CGFloat size = m[3];
    if (size <= 0) size = 12;
    CGAffineTransform unit = CGAffineTransformMake(m[0] / size, m[1] / size, m[2] / size, m[3] / size, m[4], m[5]);
    (void)t;
    CTFontRef f = CTFontCreateWithName((CFStringRef)name, size, &unit);
    if (f && !Named(f, name)) { CFRelease(f); return nil; }
    return (NSFont *)[(id)f autorelease];
}

+ (NSFont *)fontWithDescriptor:(NSFontDescriptor *)descriptor size:(CGFloat)size {
    CTFontDescriptorRef d = (CTFontDescriptorRef)descriptor;
    if (!d) return nil;
    NSDictionary *a = [(id)CTFontDescriptorCopyAttributes(d) autorelease];
    if (size <= 0) size = [[a objectForKey:(id)kCTFontSizeAttribute] doubleValue];
    if (size <= 0) size = 12;
    NSString *name = [a objectForKey:(id)kCTFontNameAttribute];
    CTFontRef f = CTFontCreateWithFontDescriptor(d, size, NULL);
    if (f && name && ![name hasPrefix:@"."] && !Named(f, name)) { CFRelease(f); return nil; }
    return (NSFont *)[(id)f autorelease];
}

+ (NSFont *)systemFontOfSize:(CGFloat)size { return UsageFont(@"CTFontRegularUsage", size > 0 ? size : 13); }
+ (NSFont *)boldSystemFontOfSize:(CGFloat)size { return UsageFont(@"CTFontBoldUsage", size > 0 ? size : 13); }
+ (NSFont *)systemFontOfSize:(CGFloat)size weight:(CGFloat)weight { return UsageFont(Weights[WeightIndex(weight)].usage, size > 0 ? size : 13); }
+ (NSFont *)monospacedSystemFontOfSize:(CGFloat)size weight:(CGFloat)weight {
    return [self fontWithName:[@".AppleSystemUIFontMonospaced-" stringByAppendingString:Weights[WeightIndex(weight)].mono] size:size > 0 ? size : 13];
}
+ (NSFont *)monospacedDigitSystemFontOfSize:(CGFloat)size weight:(CGFloat)weight {
    CTFontDescriptorRef d = CTFontCopyFontDescriptor((CTFontRef)[self systemFontOfSize:size weight:weight]);
    NSDictionary *mono = @{ @"CTFeatureTypeIdentifier": @6, @"CTFeatureSelectorIdentifier": @0 };
    CTFontDescriptorRef m = CTFontDescriptorCreateCopyWithAttributes(d, (CFDictionaryRef)@{(id)kCTFontFeatureSettingsAttribute: @[mono]});
    CTFontRef f = CTFontCreateWithFontDescriptor(m, 0, NULL);
    CFRelease(d); CFRelease(m);
    return (NSFont *)[(id)f autorelease];
}
+ (NSFont *)userFontOfSize:(CGFloat)size { return [self fontWithName:@"Helvetica" size:size > 0 ? size : 12]; }
+ (NSFont *)userFixedPitchFontOfSize:(CGFloat)size { return [self fontWithName:@"Menlo-Regular" size:size > 0 ? size : 11]; }
+ (NSFont *)labelFontOfSize:(CGFloat)size { return [self systemFontOfSize:size > 0 ? size : 10]; }
+ (NSFont *)menuFontOfSize:(CGFloat)size { return [self systemFontOfSize:size > 0 ? size : 13]; }
+ (NSFont *)menuBarFontOfSize:(CGFloat)size { return [self systemFontOfSize:size > 0 ? size : 13]; }
+ (NSFont *)messageFontOfSize:(CGFloat)size { return [self systemFontOfSize:size > 0 ? size : 13]; }
+ (NSFont *)toolTipsFontOfSize:(CGFloat)size { return [self systemFontOfSize:size > 0 ? size : 11]; }
+ (NSFont *)controlContentFontOfSize:(CGFloat)size { return [self systemFontOfSize:size > 0 ? size : 12]; }
+ (NSFont *)paletteFontOfSize:(CGFloat)size { return [self systemFontOfSize:size > 0 ? size : 11]; }
+ (NSFont *)titleBarFontOfSize:(CGFloat)size {
    if (size <= 0) size = 13;
    return Cached([NSString stringWithFormat:@"title %.17g", size], ^{ return CTFontCreateUIFontForLanguage((CTFontUIFontType)15, size, NULL); });
}
+ (CGFloat)systemFontSize { return 13; }
+ (CGFloat)smallSystemFontSize { return 11; }
+ (CGFloat)labelFontSize { return 10; }
+ (CGFloat)systemFontSizeForControlSize:(NSInteger)controlSize { return controlSize == 1 ? 11 : controlSize == 2 ? 9 : 13; }

- (NSString *)fontName {
    NSString *usage = CopyAttribute(CT, (CFStringRef)kUsage);
    if (usage && !CopyAttribute(CT, kCTFontFeatureSettingsAttribute)) {
        if ([usage isEqualToString:@"UICTFontTextStyleHeadline"]) return @".AppleSystemUIFaceHeadline";
        for (int i = 0; i < nWeights; i++) if ([usage isEqualToString:Weights[i].usage]) return Weights[i].name;
    }
    return [(id)CTFontCopyPostScriptName(CT) autorelease];
}
- (NSString *)familyName { return [(id)CTFontCopyFamilyName(CT) autorelease]; }
- (NSString *)displayName {
    if ([[self familyName] isEqualToString:@".AppleSystemUIFontMonospaced"]) { /* the name in the font file */
        CGFontRef g = CTFontCopyGraphicsFont(CT, NULL);
        NSString *n = [(id)CGFontCopyFullName(g) autorelease];
        CGFontRelease(g);
        return n;
    }
    return [(id)CTFontCopyLocalizedName(CT, kCTFontFullNameKey, NULL) autorelease] ?: [(id)CTFontCopyFullName(CT) autorelease]; }
- (CGFloat)pointSize { return CTFontGetSize(CT); }
- (CGFloat)ascender { return CTFontGetAscent(CT); }
- (CGFloat)descender { return -CTFontGetDescent(CT); }
- (CGFloat)leading { return CTFontGetLeading(CT); }
- (CGFloat)capHeight { return CTFontGetCapHeight(CT); }
- (CGFloat)xHeight { return CTFontGetXHeight(CT); }
- (CGFloat)underlinePosition { return CTFontGetUnderlinePosition(CT); }
- (CGFloat)underlineThickness { return CTFontGetUnderlineThickness(CT); }
- (CGFloat)italicAngle { return CTFontGetSlantAngle(CT); }
- (NSUInteger)numberOfGlyphs { return CTFontGetGlyphCount(CT); }
- (BOOL)isFixedPitch { return (CTFontGetSymbolicTraits(CT) & kCTFontTraitMonoSpace) != 0; }
- (NSRect)boundingRectForFont { return CTFontGetBoundingBox(CT); }
- (NSSize)maximumAdvancement {
    NSData *hhea = [(id)CTFontCopyTable(CT, kCTFontTableHhea, 0) autorelease];
    if ([hhea length] < 12) return NSZeroSize;
    const uint8_t *b = [hhea bytes];
    return NSMakeSize(((b[10] << 8) | b[11]) * CTFontGetSize(CT) / CTFontGetUnitsPerEm(CT) * CTFontGetMatrix(CT).a, 0);
}
- (const CGFloat *)matrix {
    CGAffineTransform t = CTFontGetMatrix(CT);
    CGFloat s = CTFontGetSize(CT);
    NSMutableData *d = [NSMutableData dataWithLength:6 * sizeof(CGFloat)];
    CGFloat *m = [d mutableBytes];
    m[0] = t.a * s; m[1] = t.b * s; m[2] = t.c * s; m[3] = t.d * s; m[4] = t.tx; m[5] = t.ty;
    return m;
}
- (NSAffineTransform *)textTransform {
    NSAffineTransform *r = [NSAffineTransform transform];
    if (!CGAffineTransformIsIdentity(CTFontGetMatrix(CT))) {
        const CGFloat *m = [self matrix];
        NSAffineTransformStruct t = { m[0], m[1], m[2], m[3], m[4], m[5] };
        [r setTransformStruct:t];
    }
    return r;
}
- (NSStringEncoding)mostCompatibleStringEncoding { return CFStringConvertEncodingToNSStringEncoding(CTFontGetStringEncoding(CT)); }
- (BOOL)isVertical { return NO; }
- (NSUInteger)renderingMode { return 1; }
- (NSFont *)screenFont { return self; }
- (NSFont *)printerFont { return self; }
- (NSCharacterSet *)coveredCharacterSet { return [(id)CTFontCopyCharacterSet(CT) autorelease]; }
- (CGGlyph)glyphWithName:(NSString *)name { return CTFontGetGlyphWithName(CT, (CFStringRef)name); }
- (NSSize)advancementForCGGlyph:(CGGlyph)glyph {
    CGSize a = CGSizeZero;
    CTFontGetAdvancesForGlyphs(CT, kCTFontOrientationHorizontal, &glyph, &a, 1);
    return a;
}
- (NSRect)boundingRectForCGGlyph:(CGGlyph)glyph { return CTFontGetBoundingRectsForGlyphs(CT, kCTFontOrientationHorizontal, &glyph, NULL, 1); }
- (NSFont *)fontWithSize:(CGFloat)size {
    if (size == CTFontGetSize(CT)) return self;
    NSString *usage = CopyAttribute(CT, (CFStringRef)kUsage);
    if (usage) return UsageFont(usage, size);
    return [NSFont fontWithName:[self fontName] size:size];
}
- (NSFontDescriptor *)fontDescriptor { return (NSFontDescriptor *)[(id)CTFontCopyFontDescriptor(CT) autorelease]; }

- (id)copyWithZone:(NSZone *)zone { return [self retain]; }

/* CoreText calls this on the font of a run before it draws, with AppKit's current graphics context (decompiled). */
- (void)setInContext:(id)context {
    CGContextRef c = [(NSFontContext *)context CGContext];
    CGFontRef font = CTFontCopyGraphicsFont(CT, NULL);
    CGContextSetFont(c, font);
    CGFontRelease(font);
    CGContextSetFontSize(c, CTFontGetSize(CT));
    if (CGContextSetFontRenderingStyle && CGContextGetFontAntialiasingStyle)
        CGContextSetFontRenderingStyle(c, CGContextGetFontAntialiasingStyle(c) | 13 | (CGContextGetShouldSmoothFonts && CGContextGetShouldSmoothFonts(c) ? 2 : 0));
}
- (NSString *)description {
    return [NSString stringWithFormat:@"\"%@ %.2f pt. P [] (%p) fobj=%p, spc=%.2f\"", [self fontName], (double)CTFontGetSize(CT), self, self,
            (double)[self advancementForCGGlyph:[self glyphWithName:@"space"]].width];
}

- (Class)classForCoder { return [NSFont class]; }
- (void)encodeWithCoder:(NSCoder *)coder {
    int flags = 16;
    NSString *usage = CopyAttribute(CT, (CFStringRef)kUsage);
    for (int i = 0; i < nWeights; i++) if ([usage isEqualToString:Weights[i].usage] && Weights[i].archiveFlags) flags = Weights[i].archiveFlags;
    [coder encodeObject:[self fontName] forKey:@"NSName"];
    [coder encodeDouble:CTFontGetSize(CT) forKey:@"NSSize"];
    [coder encodeInt:flags forKey:@"NSfFlags"];
}
- (id)initWithCoder:(NSCoder *)coder {
    NSString *name = [coder decodeObjectOfClass:[NSString class] forKey:@"NSName"];
    double size = [coder decodeDoubleForKey:@"NSSize"];
    [self release];
    return [[NSFont fontWithName:name size:size] retain];
}
@end

@implementation UIFont
@end

/* the class of every CTFont */
@interface NSCTFont : UIFont
@end
@implementation NSCTFont
- (id)retain { return (id)CFRetain(self); }
- (oneway void)release { CFRelease(self); }
- (NSUInteger)retainCount { return CFGetRetainCount(self); }
- (BOOL)_tryRetain { CFRetain(self); return YES; }
- (BOOL)_isDeallocating { return NO; }
- (BOOL)allowsWeakReference { return YES; }
- (BOOL)retainWeakReference { CFRetain(self); return YES; }
- (NSUInteger)_cfTypeID { return CTFontGetTypeID(); }
- (BOOL)isEqual:(id)other { return other == self || (other && CFGetTypeID(other) == CTFontGetTypeID() && CFEqual(self, other)); }
- (NSUInteger)hash { return CFHash(self); }
- (void)dealloc { if (0) [super dealloc]; }
@end
