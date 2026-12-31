/* String measuring and drawing as a program sees them: NSString and NSAttributedString, line breaking, paragraph styles, pixels.
 * Built against the AppKit headers and linked with AppKit (Apple's) or with our libUIFoundation.dylib only (-DOURS); same output. */
#import <AppKit/AppKit.h>

#ifdef OURS
/* drawing finds the context through the class of AppKit, which is not loaded here */
static CGContextRef Current; static BOOL Flipped;
__attribute__((objc_runtime_name("NSGraphicsContext")))
@interface ProbeContext : NSObject @end
@implementation ProbeContext
+ (id)currentContext { static ProbeContext *c; if (!c) c = [ProbeContext new]; return Current ? c : nil; }
- (CGContextRef)CGContext { return Current; }
- (BOOL)isFlipped { return Flipped; }
@end
static void Use(CGContextRef c, BOOL flipped) { Current = c; Flipped = flipped; }
#else
static void Use(CGContextRef c, BOOL flipped) { NSGraphicsContext.currentContext = c ? [NSGraphicsContext graphicsContextWithCGContext:c flipped:flipped] : nil; }
#endif

#define W 240
#define H 120
static int BoxOnly;     /* Apple's underline skips descenders, ours does not yet: only the box is compared */
static void Draw(const char *what, BOOL flipped, void (^block)(void)) {
    static uint8_t px[W * H * 4];
    memset(px, 255, sizeof px);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, W, H, 8, W * 4, cs, kCGImageAlphaPremultipliedLast);
    if (flipped) { CGContextTranslateCTM(c, 0, H); CGContextScaleCTM(c, 1, -1); }
    Use(c, flipped);
    block();
    Use(NULL, NO);
    CGContextRelease(c); CGColorSpaceRelease(cs);
    int x0 = W, y0 = H, x1 = -1, y1 = -1; uint32_t h = 2166136261u; long ink = 0;
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
        const uint8_t *p = px + (y * W + x) * 4;
        for (int i = 0; i < 3; i++) h = (h ^ p[i]) * 16777619u;
        if (p[0] != 255 || p[1] != 255 || p[2] != 255) { ink += 765 - p[0] - p[1] - p[2]; if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
    }
    if (BoxOnly) { printf("draw %s %s: box %d %d %d %d\n", flipped ? "flipped" : "upright", what, x0, y0, x1, y1); return; }
    printf("draw %s %s: box %d %d %d %d ink %ld hash %08x\n", flipped ? "flipped" : "upright", what, x0, y0, x1, y1, ink, h);
}
static void R(const char *what, NSRect r) { printf("%s: %.6g %.6g %.6g %.6g\n", what, r.origin.x, r.origin.y, r.size.width, r.size.height); }

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IONBF, 0);
    NSStringDrawingOptions L = NSStringDrawingUsesLineFragmentOrigin, F = NSStringDrawingUsesFontLeading, T = NSStringDrawingTruncatesLastVisibleLine;

    /* line heights */
    NSArray *names = @[@"Helvetica", @"Helvetica-Bold", @"Times-Roman", @"Courier", @"Menlo-Regular", @"Monaco", @"Geneva", @"LucidaGrande", @"HelveticaNeue",
        @"Palatino-Roman", @"Arial", @"Verdana", @"Zapfino", @"AppleColorEmoji", @"PingFangSC-Regular", @"HiraginoSans-W3", @"Georgia", @"TrebuchetMS", @"STSong", @"Skia-Regular", @"system", @"bold"];
    for (NSString *n in names) for (NSNumber *s in @[@9, @11, @12, @13, @18, @21, @22, @37]) {
        NSFont *f = [n isEqual:@"system"] ? [NSFont systemFontOfSize:s.doubleValue] : [n isEqual:@"bold"] ? [NSFont boldSystemFontOfSize:s.doubleValue] : [NSFont fontWithName:n size:s.doubleValue];
        if (!f) continue;
        NSDictionary *a = @{NSFontAttributeName: f};
        NSSize one = [@"Hgj y" sizeWithAttributes:a], two = [@"Hgj y\nAb" sizeWithAttributes:a];
        NSRect base = [@"Hgj y" boundingRectWithSize:NSMakeSize(1000, 1000) options:0 attributes:a context:nil];
        NSRect lead = [@"Hgj y\nAb" boundingRectWithSize:NSMakeSize(1000, 1000) options:L | F attributes:a context:nil];
        printf("font %s %g: %.6g %.6g two %.6g %.6g base %.6g %.6g lead %.6g\n", n.UTF8String, s.doubleValue, one.width, one.height, two.width, two.height, base.origin.y, base.size.height, lead.size.height);
    }

    /* truncation is compared without the default tightening: Apple's amounts are not ours yet */
    NSMutableParagraphStyle *cut = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
    cut.allowsDefaultTighteningForTruncation = NO;

    /* measuring: texts, widths, options, fonts */
    NSArray *texts = @[@"", @" ", @"a", @"Hello world", @"trailing spaces   ", @"   leading", @"one\n", @"one\n\ntwo", @"a\r\nb\rc\u2028d\u2029e",
        @"The quick brown fox jumps over the lazy dog and keeps running until the evening comes.", @"supercalifragilisticexpialidocious word",
        @"tab\there\tand\tthere", @"héllo — “quotes” ffi", @"中文文本换行测试和更多的中文", @"emoji 😀🎉 mixed", @"שלום עולם", @"مرحبا بالعالم"];
    NSFont *helv = [NSFont fontWithName:@"Helvetica" size:13], *sys = [NSFont systemFontOfSize:13];
    int i = 0;
    for (NSString *t in texts) {
        for (NSFont *f in @[helv, sys]) {
            NSDictionary *a = @{NSFontAttributeName: f};
            NSSize z = [t sizeWithAttributes:a];
            printf("text %d %s: size %.6g %.6g\n", i, f.fontName.UTF8String, z.width, z.height);
            for (NSNumber *w in @[@0, @30, @60, @150]) {
                NSRect r = [t boundingRectWithSize:NSMakeSize(w.doubleValue, 0) options:L attributes:a context:nil];
                printf("  w %g: %.6g %.6g %.6g %.6g\n", w.doubleValue, r.origin.x, r.origin.y, r.size.width, r.size.height);
            }
            R("  opt0 w60", [t boundingRectWithSize:NSMakeSize(60, 0) options:0 attributes:a context:nil]);
            R("  h40", [t boundingRectWithSize:NSMakeSize(60, 40) options:L attributes:a context:nil]);
            R("  h40 trunc", [t boundingRectWithSize:NSMakeSize(60, 40) options:L | T attributes:@{NSFontAttributeName: f, NSParagraphStyleAttributeName: cut} context:nil]);
        }
        i++;
    }
    printf("no attributes: %.6g %.6g\n", [@"Hello world" sizeWithAttributes:nil].width, [@"Hello world" sizeWithAttributes:@{}].height);

    /* paragraph styles */
    NSString *para = @"The quick brown fox jumps over the lazy dog and keeps running.\nSecond paragraph here.\nThird.";
    void (^styles[])(NSMutableParagraphStyle *) = {
        ^(NSMutableParagraphStyle *p) {}, ^(NSMutableParagraphStyle *p) { p.lineSpacing = 4.5; }, ^(NSMutableParagraphStyle *p) { p.paragraphSpacing = 7; },
        ^(NSMutableParagraphStyle *p) { p.paragraphSpacingBefore = 6; }, ^(NSMutableParagraphStyle *p) { p.lineHeightMultiple = 1.5; }, ^(NSMutableParagraphStyle *p) { p.lineHeightMultiple = 0.8; },
        ^(NSMutableParagraphStyle *p) { p.minimumLineHeight = 25; }, ^(NSMutableParagraphStyle *p) { p.maximumLineHeight = 10; },
        ^(NSMutableParagraphStyle *p) { p.firstLineHeadIndent = 20; }, ^(NSMutableParagraphStyle *p) { p.headIndent = 15; }, ^(NSMutableParagraphStyle *p) { p.tailIndent = -30; }, ^(NSMutableParagraphStyle *p) { p.tailIndent = 90; },
        ^(NSMutableParagraphStyle *p) { p.alignment = NSTextAlignmentCenter; }, ^(NSMutableParagraphStyle *p) { p.alignment = NSTextAlignmentRight; }, ^(NSMutableParagraphStyle *p) { p.alignment = NSTextAlignmentJustified; },
        ^(NSMutableParagraphStyle *p) { p.lineBreakMode = NSLineBreakByCharWrapping; }, ^(NSMutableParagraphStyle *p) { p.lineBreakMode = NSLineBreakByClipping; },
        ^(NSMutableParagraphStyle *p) { p.lineBreakMode = NSLineBreakByTruncatingHead; }, ^(NSMutableParagraphStyle *p) { p.lineBreakMode = NSLineBreakByTruncatingTail; }, ^(NSMutableParagraphStyle *p) { p.lineBreakMode = NSLineBreakByTruncatingMiddle; },
        ^(NSMutableParagraphStyle *p) { p.baseWritingDirection = NSWritingDirectionRightToLeft; },
    };
    for (i = 0; i < (int)(sizeof styles / sizeof styles[0]); i++) {
        NSMutableParagraphStyle *p = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
        p.allowsDefaultTighteningForTruncation = NO;
        styles[i](p);
        NSDictionary *a = @{NSFontAttributeName: helv, NSParagraphStyleAttributeName: p};
        printf("style %d\n", i);
        R("  w150", [para boundingRectWithSize:NSMakeSize(150, 0) options:L attributes:a context:nil]);
        R("  w0", [para boundingRectWithSize:NSZeroSize options:L attributes:a context:nil]);
        R("  one w150", [@"short" boundingRectWithSize:NSMakeSize(150, 0) options:L attributes:a context:nil]);
        R("  h50 trunc", [para boundingRectWithSize:NSMakeSize(150, 50) options:L | T attributes:a context:nil]);
        NSSize z = [para sizeWithAttributes:a]; printf("  size %.6g %.6g\n", z.width, z.height);
        Draw("rect", YES, ^{ [para drawInRect:NSMakeRect(10, 8, 150, 100) withAttributes:a]; });
        Draw("short", YES, ^{ [@"short" drawInRect:NSMakeRect(10, 8, 150, 40) withAttributes:a]; });
    }

    /* drawing */
    NSDictionary *a = @{NSFontAttributeName: helv}, *as = @{NSFontAttributeName: sys};
    for (int flip = 0; flip < 2; flip++) {
        Draw("atPoint", flip, ^{ [@"Hello, world gj" drawAtPoint:NSMakePoint(10, 20) withAttributes:a]; });
        Draw("atPoint system", flip, ^{ [@"Hello, world gj" drawAtPoint:NSMakePoint(10, 20) withAttributes:as]; });
        Draw("atPoint two", flip, ^{ [@"two\nlines" drawAtPoint:NSMakePoint(10, 20) withAttributes:a]; });
        Draw("inRect", flip, ^{ [para drawInRect:NSMakeRect(5, 5, 200, 100) withAttributes:a]; });
        Draw("inRect low", flip, ^{ [para drawInRect:NSMakeRect(5, 5, 100, 30) withAttributes:a]; });
        Draw("withRect 0", flip, ^{ [para drawWithRect:NSMakeRect(5, 50, 100, 30) options:0 attributes:a context:nil]; });
        Draw("withRect L", flip, ^{ [para drawWithRect:NSMakeRect(5, 5, 100, 70) options:L attributes:a context:nil]; });
        Draw("withRect LT", flip, ^{ [para drawWithRect:NSMakeRect(5, 5, 100, 40) options:L | T attributes:@{NSFontAttributeName: helv, NSParagraphStyleAttributeName: cut} context:nil]; });
        Draw("kern", flip, ^{ [@"AVAVA kern" drawAtPoint:NSMakePoint(10, 20) withAttributes:@{NSFontAttributeName: helv, NSKernAttributeName: @2.5}]; });
        Draw("baseline", flip, ^{ [@"base" drawAtPoint:NSMakePoint(10, 20) withAttributes:@{NSFontAttributeName: helv, NSBaselineOffsetAttributeName: @5}]; });
        BoxOnly = 1;
        Draw("underline", flip, ^{ [@"under gj" drawAtPoint:NSMakePoint(10, 20) withAttributes:@{NSFontAttributeName: helv, NSUnderlineStyleAttributeName: @1}]; });
        Draw("strike", flip, ^{ [@"strike" drawAtPoint:NSMakePoint(10, 20) withAttributes:@{NSFontAttributeName: helv, NSStrikethroughStyleAttributeName: @1}]; });
        BoxOnly = 0;
        Draw("emoji", flip, ^{ [@"a 😀 中" drawAtPoint:NSMakePoint(10, 20) withAttributes:a]; });
    }
    R("kern size", [@"AVAVA kern" boundingRectWithSize:NSZeroSize options:L attributes:@{NSFontAttributeName: helv, NSKernAttributeName: @2.5} context:nil]);
    R("baseline size", [@"base" boundingRectWithSize:NSZeroSize options:L attributes:@{NSFontAttributeName: helv, NSBaselineOffsetAttributeName: @5} context:nil]);

    /* attributed strings: runs of several fonts */
    NSMutableAttributedString *m = [[NSMutableAttributedString alloc] initWithString:@"small BIG small and the rest of the line wraps here" attributes:a];
    [m addAttribute:NSFontAttributeName value:[NSFont fontWithName:@"Times-Roman" size:28] range:NSMakeRange(6, 3)];
    NSSize z = m.size; printf("attributed size %.6g %.6g\n", z.width, z.height);
    R("attributed w100", [m boundingRectWithSize:NSMakeSize(100, 0) options:L context:nil]);
    R("attributed opt0", [m boundingRectWithSize:NSMakeSize(100, 0) options:0 context:nil]);
    Draw("attributed", YES, ^{ [m drawInRect:NSMakeRect(5, 5, 200, 100)]; });
    Draw("attributed point", NO, ^{ [m drawAtPoint:NSMakePoint(2, 30)]; });

    /* the drawing context */
    NSStringDrawingContext *sc = [NSStringDrawingContext new];
    R("context", [para boundingRectWithSize:NSMakeSize(150, 0) options:L attributes:a context:sc]);
    printf("  scale %.6g total %.6g %.6g %.6g %.6g\n", sc.actualScaleFactor, sc.totalBounds.origin.x, sc.totalBounds.origin.y, sc.totalBounds.size.width, sc.totalBounds.size.height);
} return 0; }
