/* TextKit 1 as a program sees it: NSTextStorage, NSLayoutManager, NSTextContainer: line fragments, glyph positions, hit testing, pixels.
 * Built against the AppKit headers and linked with AppKit (Apple's) or with our libUIFoundation.dylib only (-DOURS); same output. */
#import <AppKit/AppKit.h>

#ifdef OURS
static CGContextRef Current;
__attribute__((objc_runtime_name("NSGraphicsContext")))
@interface ProbeContext : NSObject @end
@implementation ProbeContext
+ (id)currentContext { static ProbeContext *c; if (!c) c = [ProbeContext new]; return Current ? c : nil; }
- (CGContextRef)CGContext { return Current; }
- (BOOL)isFlipped { return YES; }
@end
static void Use(CGContextRef c) { Current = c; }
#else
static void Use(CGContextRef c) { NSGraphicsContext.currentContext = c ? [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES] : nil; }
#endif

#define W 240
#define H 120
static void Draw(NSLayoutManager *lm, NSRange glyphs) {
    static uint8_t px[W * H * 4];
    memset(px, 255, sizeof px);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, W, H, 8, W * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextTranslateCTM(c, 0, H); CGContextScaleCTM(c, 1, -1);
    Use(c);
    [lm drawBackgroundForGlyphRange:glyphs atPoint:NSMakePoint(8, 6)];
    [lm drawGlyphsForGlyphRange:glyphs atPoint:NSMakePoint(8, 6)];
    Use(NULL);
    CGContextRelease(c); CGColorSpaceRelease(cs);
    uint32_t h = 2166136261u; long ink = 0;
    for (int i = 0; i < W * H * 4; i += 4) { for (int k = 0; k < 3; k++) h = (h ^ px[i + k]) * 16777619u; ink += 765 - px[i] - px[i + 1] - px[i + 2]; }
    printf("  draw %lu,%lu: ink %ld hash %08x\n", glyphs.location, glyphs.length, ink, h);
}
static const char *R(NSRect r) { static char b[4][96]; static int i; i = (i + 1) % 4; snprintf(b[i], 96, "{%.6g %.6g %.6g %.6g}", r.origin.x, r.origin.y, r.size.width, r.size.height); return b[i]; }

static void Dump(const char *what, NSLayoutManager *lm, NSTextContainer *tc) {
    printf("== %s\n", what);
    [lm ensureLayoutForTextContainer:tc];
    NSRange all = [lm glyphRangeForTextContainer:tc];
    printf("  glyphs %lu range %lu,%lu used %s\n", lm.numberOfGlyphs, all.location, all.length, R([lm usedRectForTextContainer:tc]));
    for (NSUInteger g = 0; g < NSMaxRange(all); ) {
        NSRange line;
        NSRect f = [lm lineFragmentRectForGlyphAtIndex:g effectiveRange:&line], u = [lm lineFragmentUsedRectForGlyphAtIndex:g effectiveRange:NULL];
        NSRange chars = [lm characterRangeForGlyphRange:line actualGlyphRange:NULL];
        NSPoint a = [lm locationForGlyphAtIndex:line.location], z = [lm locationForGlyphAtIndex:NSMaxRange(line) - 1];
        printf("  line %lu,%lu chars %lu,%lu frag %s used %s first %.6g %.6g last %.6g %.6g\n", line.location, line.length, chars.location, chars.length, R(f), R(u), a.x, a.y, z.x, z.y);
        g = NSMaxRange(line);
    }
    if (lm.extraLineFragmentRect.size.height > 0) printf("  extra %s %s\n", R(lm.extraLineFragmentRect), R(lm.extraLineFragmentUsedRect));
    if (all.length > 8) {
        NSRange some = NSMakeRange(3, 5);
        printf("  bounds 3,5 %s all %s\n", R([lm boundingRectForGlyphRange:some inTextContainer:tc]), R([lm boundingRectForGlyphRange:all inTextContainer:tc]));
        printf("  glyph of char 5: %lu, char of glyph 5: %lu, prop 4: %ld\n", [lm glyphIndexForCharacterAtIndex:5], [lm characterIndexForGlyphAtIndex:5], (long)[lm propertyForGlyphAtIndex:4]);
    }
    for (NSValue *v in @[[NSValue valueWithPoint:NSMakePoint(0, 0)], [NSValue valueWithPoint:NSMakePoint(40, 8)], [NSValue valueWithPoint:NSMakePoint(500, 8)],
                         [NSValue valueWithPoint:NSMakePoint(22, 24)], [NSValue valueWithPoint:NSMakePoint(10, 500)]]) {
        NSPoint p = v.pointValue;
        CGFloat part = -1, ins = -1;
        NSUInteger g = [lm glyphIndexForPoint:p inTextContainer:tc fractionOfDistanceThroughGlyph:&part];
        NSUInteger c = [lm characterIndexForPoint:p inTextContainer:tc fractionOfDistanceBetweenInsertionPoints:&ins];
        printf("  point %g,%g: glyph %lu %.4g char %lu %.4g in %lu,%lu\n", p.x, p.y, g, part, c, ins,
               [lm glyphRangeForBoundingRect:NSMakeRect(p.x, p.y, 30, 10) inTextContainer:tc].location, [lm glyphRangeForBoundingRect:NSMakeRect(p.x, p.y, 30, 10) inTextContainer:tc].length);
    }
    Draw(lm, all);
}

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IONBF, 0);
    NSFont *helv = [NSFont fontWithName:@"Helvetica" size:13], *sys = [NSFont systemFontOfSize:13];
    NSString *para = @"The quick brown fox jumps over the lazy dog and keeps running.\nSecond paragraph here.\nThird.";
    NSTextStorage *ts = [[NSTextStorage alloc] initWithString:para attributes:@{NSFontAttributeName: helv}];
    NSLayoutManager *lm = [NSLayoutManager new];
    NSTextContainer *tc = [[NSTextContainer alloc] initWithSize:NSMakeSize(200, 1000)];
    [lm addTextContainer:tc];
    [ts addLayoutManager:lm];
    printf("defaults padding %g usesLeading %d containers %lu same %d %d\n", tc.lineFragmentPadding, lm.usesFontLeading, lm.textContainers.count, lm.textStorage == ts, tc.layoutManager == lm);
    Dump("plain", lm, tc);
    [ts addAttribute:NSFontAttributeName value:[NSFont fontWithName:@"Times-Roman" size:24] range:NSMakeRange(4, 11)];
    Dump("mixed fonts", lm, tc);
    [ts replaceCharactersInRange:NSMakeRange(0, ts.length) withString:@"short\n"];
    Dump("trailing newline", lm, tc);
    [ts replaceCharactersInRange:NSMakeRange(0, ts.length) withString:@""];
    Dump("empty", lm, tc);
    [ts replaceCharactersInRange:NSMakeRange(0, 0) withString:@"tabs\tand\tspaces    and a supercalifragilisticexpialidocious_word_that_does_not_fit_in_one_line end"];
    [ts addAttribute:NSFontAttributeName value:sys range:NSMakeRange(0, ts.length)];
    Dump("system font", lm, tc);
    tc.size = NSMakeSize(120, 40);
    Dump("small container", lm, tc);
    tc.size = NSMakeSize(200, 1000);
    tc.lineFragmentPadding = 0;
    tc.maximumNumberOfLines = 2;
    Dump("two lines", lm, tc);
    tc.maximumNumberOfLines = 0;
    NSMutableParagraphStyle *p = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
    p.alignment = NSTextAlignmentCenter; p.lineSpacing = 3; p.paragraphSpacing = 5; p.firstLineHeadIndent = 12;
    [ts setAttributedString:[[NSAttributedString alloc] initWithString:para attributes:@{NSFontAttributeName: helv, NSParagraphStyleAttributeName: p}]];
    Dump("centred", lm, tc);
    p = [p mutableCopy]; p.alignment = NSTextAlignmentRight; p.lineHeightMultiple = 1.3;
    [ts addAttribute:NSParagraphStyleAttributeName value:p range:NSMakeRange(0, ts.length)];
    Dump("right", lm, tc);
    for (int al = 0; al < 4; al++) {
        NSMutableParagraphStyle *q = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
        q.alignment = al == 0 ? NSTextAlignmentCenter : al == 1 ? NSTextAlignmentRight : al == 2 ? NSTextAlignmentJustified : NSTextAlignmentLeft;
        if (al == 3) { q.headIndent = 10; q.firstLineHeadIndent = 25; q.tailIndent = -20; q.paragraphSpacingBefore = 4; q.lineSpacing = 2; }
        tc.lineFragmentPadding = 5;
        [ts setAttributedString:[[NSAttributedString alloc] initWithString:para attributes:@{NSFontAttributeName: helv, NSParagraphStyleAttributeName: q}]];
        Dump(al == 0 ? "padded centre" : al == 1 ? "padded right" : al == 2 ? "padded justified" : "padded indents", lm, tc);
    }
    lm.usesFontLeading = NO;
    [ts setAttributedString:[[NSAttributedString alloc] initWithString:@"Monaco leading\nsecond" attributes:@{NSFontAttributeName: [NSFont fontWithName:@"Monaco" size:13]}]];
    Dump("no leading", lm, tc);
    lm.usesFontLeading = YES;
    Dump("leading", lm, tc);
    printf("line height %g baseline %g\n", [lm defaultLineHeightForFont:helv], [lm defaultBaselineOffsetForFont:helv]);
} return 0; }
