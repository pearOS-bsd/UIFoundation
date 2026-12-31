/* NSShadow, text attachments and RTF as a program sees them.  Built against the AppKit headers and linked with AppKit (Apple's) or with our
 * libUIFoundation.dylib only (-DOURS); same output. */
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
/* NSColor is AppKit's: the same colours as CoreGraphics objects, with the methods UIFoundation asks for */
__attribute__((objc_runtime_name("NSColor")))
@interface ProbeColor : NSObject { @public CGFloat r, g, b, a; BOOL generic; } @end
@implementation ProbeColor
+ (ProbeColor *)colorWithSRGBRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a { ProbeColor *c = [ProbeColor new]; c->r = r; c->g = g; c->b = b; c->a = a; return c; }
+ (ProbeColor *)colorWithCalibratedRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a { ProbeColor *c = [self colorWithSRGBRed:r green:g blue:b alpha:a]; c->generic = YES; return c; }
- (CGColorRef)CGColor { return (CGColorRef)CFAutorelease(generic ? CGColorCreateGenericRGB(r, g, b, a) : CGColorCreateSRGB(r, g, b, a)); }
@end
#define NSColor ProbeColor
#else
static void Use(CGContextRef c) { NSGraphicsContext.currentContext = c ? [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES] : nil; }
#endif

#define W 200
#define H 100
static void Draw(const char *what, void (^block)(void)) {
    static uint8_t px[W * H * 4];
    memset(px, 255, sizeof px);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, W, H, 8, W * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextTranslateCTM(c, 0, H); CGContextScaleCTM(c, 1, -1);
    Use(c);
    block();
    Use(NULL);
    CGContextRelease(c); CGColorSpaceRelease(cs);
    uint32_t h = 2166136261u; long ink = 0; int x0 = W, y0 = H, x1 = -1, y1 = -1;
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
        const uint8_t *p = px + (y * W + x) * 4;
        for (int i = 0; i < 3; i++) h = (h ^ p[i]) * 16777619u;
        if (p[0] != 255 || p[1] != 255 || p[2] != 255) { ink += 765 - p[0] - p[1] - p[2]; if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
    }
    printf("draw %s: box %d %d %d %d ink %ld hash %08x\n", what, x0, y0, x1, y1, ink, h);
}

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IONBF, 0);
    NSFont *helv = [NSFont fontWithName:@"Helvetica" size:13];

    NSShadow *s = [NSShadow new];
    printf("shadow new: %g,%g %g color %d\n", s.shadowOffset.width, s.shadowOffset.height, s.shadowBlurRadius, s.shadowColor != nil);
    s.shadowOffset = NSMakeSize(3, -4); s.shadowBlurRadius = 2;
    NSShadow *t = [s copy];
    printf("copy: %g,%g %g equal %d %d\n", t.shadowOffset.width, t.shadowOffset.height, t.shadowBlurRadius, [s isEqual:t], t != s);
    t.shadowBlurRadius = 1;
    printf("changed equal %d\n", [s isEqual:t]);
    NSData *a = [NSKeyedArchiver archivedDataWithRootObject:s requiringSecureCoding:YES error:NULL];
    NSShadow *u = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSShadow class] fromData:a error:NULL];
    printf("archive: %g,%g %g\n", u.shadowOffset.width, u.shadowOffset.height, u.shadowBlurRadius);
    for (int i = 0; i < 3; i++) {
        NSShadow *w = [NSShadow new];
        w.shadowOffset = i == 0 ? NSMakeSize(3, -4) : i == 1 ? NSMakeSize(-2, 5) : NSMakeSize(0, 0); w.shadowBlurRadius = i == 2 ? 6 : 0;
        if (i == 1) w.shadowColor = [NSColor colorWithSRGBRed:1 green:0 blue:0 alpha:1];
        Draw("shadow text", ^{ [@"Shadow" drawAtPoint:NSMakePoint(20, 20) withAttributes:@{NSFontAttributeName: helv, NSShadowAttributeName: w}]; });
    }

    /* attachments */
    NSTextAttachment *att = [[NSTextAttachment alloc] initWithData:[@"x" dataUsingEncoding:NSUTF8StringEncoding] ofType:@"public.plain-text"];
    printf("attachment: bounds %g %g %g %g\n", att.bounds.origin.x, att.bounds.origin.y, att.bounds.size.width, att.bounds.size.height);
    NSArray *bounds = @[[NSValue valueWithRect:NSMakeRect(0, 0, 20, 20)], [NSValue valueWithRect:NSMakeRect(0, -5, 30, 24)], [NSValue valueWithRect:NSMakeRect(0, 4, 8, 6)]];
    for (NSValue *v in bounds) {
        att.bounds = v.rectValue;
        NSMutableAttributedString *m = [[NSMutableAttributedString alloc] initWithString:@"ab " attributes:@{NSFontAttributeName: helv}];
        [m appendAttributedString:[NSAttributedString attributedStringWithAttachment:att]];
        [m appendAttributedString:[[NSAttributedString alloc] initWithString:@" cd" attributes:@{NSFontAttributeName: helv}]];
        [m addAttribute:NSFontAttributeName value:helv range:NSMakeRange(0, m.length)];
        NSSize z = m.size;
        printf("  with %g %g %g %g: length %lu char %x size %.6g %.6g\n", att.bounds.origin.x, att.bounds.origin.y, att.bounds.size.width, att.bounds.size.height, m.length, [m.string characterAtIndex:3], z.width, z.height);
        NSTextStorage *ts = [[NSTextStorage alloc] initWithAttributedString:m];
        NSLayoutManager *lm = [NSLayoutManager new];
        NSTextContainer *tc = [[NSTextContainer alloc] initWithSize:NSMakeSize(100, 500)];
        [lm addTextContainer:tc]; [ts addLayoutManager:lm];
        NSRect r = [lm usedRectForTextContainer:tc], f = [lm lineFragmentRectForGlyphAtIndex:3 effectiveRange:NULL];
        [lm ensureLayoutForTextContainer:tc];
        r = [lm usedRectForTextContainer:tc];
        NSPoint p = [lm locationForGlyphAtIndex:3], q = [lm locationForGlyphAtIndex:4];
        printf("  layout used %.6g %.6g frag %.6g at %.6g %.6g next %.6g\n", r.size.width, r.size.height, f.size.height, p.x, p.y, q.x);
    }

    /* RTF: what Apple writes, and what is read back */
    NSMutableParagraphStyle *ps = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
    ps.alignment = NSTextAlignmentCenter; ps.lineSpacing = 2; ps.paragraphSpacing = 6; ps.firstLineHeadIndent = 18; ps.headIndent = 9;
    NSMutableAttributedString *m = [[NSMutableAttributedString alloc] initWithString:@"Plain bold italic under strike {braces} back\\slash\n\ttab — “quotes” é 中 😀\nsecond\nred on yellow" attributes:@{NSFontAttributeName: helv}];
    NSString *x = m.string;
    [m addAttribute:NSFontAttributeName value:[NSFont fontWithName:@"Helvetica-Bold" size:13] range:[x rangeOfString:@"bold"]];
    [m addAttribute:NSFontAttributeName value:[NSFont fontWithName:@"Times-Italic" size:18] range:[x rangeOfString:@"italic"]];
    [m addAttribute:NSUnderlineStyleAttributeName value:@1 range:[x rangeOfString:@"under"]];
    [m addAttribute:NSStrikethroughStyleAttributeName value:@1 range:[x rangeOfString:@"strike"]];
    [m addAttribute:NSParagraphStyleAttributeName value:ps range:[x rangeOfString:@"second\n"]];
    [m addAttribute:NSForegroundColorAttributeName value:[NSColor colorWithSRGBRed:1 green:0 blue:0 alpha:1] range:[x rangeOfString:@"red"]];
    [m addAttribute:NSBackgroundColorAttributeName value:[NSColor colorWithSRGBRed:1 green:1 blue:0 alpha:1] range:[x rangeOfString:@"yellow"]];
    NSMutableAttributedString *n = [[NSMutableAttributedString alloc] initWithString:@"link super sub kern base shade\nj\nr\nl\n" attributes:@{NSFontAttributeName: helv}];
    NSString *y = n.string;
    [n addAttribute:NSLinkAttributeName value:[NSURL URLWithString:@"https://example.org/a"] range:[y rangeOfString:@"link"]];
    [n addAttribute:NSSuperscriptAttributeName value:@1 range:[y rangeOfString:@"super"]];
    [n addAttribute:NSSuperscriptAttributeName value:@-1 range:[y rangeOfString:@"sub"]];
    [n addAttribute:NSKernAttributeName value:@1.5 range:[y rangeOfString:@"kern"]];
    [n addAttribute:NSBaselineOffsetAttributeName value:@3 range:[y rangeOfString:@"base"]];
    NSShadow *sh = [NSShadow new]; sh.shadowOffset = NSMakeSize(1, -2); sh.shadowBlurRadius = 3;
    sh.shadowColor = [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:.5];
    [n addAttribute:NSShadowAttributeName value:sh range:[y rangeOfString:@"shade"]];
    int k = 0;
    for (NSString *w in @[@"j\n", @"r\n", @"l\n"]) {
        NSMutableParagraphStyle *q = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
        q.alignment = k == 0 ? NSTextAlignmentJustified : k == 1 ? NSTextAlignmentRight : NSTextAlignmentLeft;
        if (k == 0) { q.tailIndent = -20; q.lineHeightMultiple = 1.5; q.paragraphSpacingBefore = 4; }
        if (k == 1) {
            q.minimumLineHeight = 20; q.maximumLineHeight = 24; q.defaultTabInterval = 36;
            q.tabStops = @[[[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft location:100 options:@{}],
                           [[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentCenter location:200 options:@{}],
                           [[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentRight location:300 options:@{}]];
        }
        [n addAttribute:NSParagraphStyleAttributeName value:q range:[y rangeOfString:w]]; k++;
    }
    for (NSAttributedString *src in @[[[NSAttributedString alloc] initWithString:@"Hello" attributes:@{NSFontAttributeName: helv}], [[NSAttributedString alloc] initWithString:@""], m, n]) {
        NSData *rtf = [src RTFFromRange:NSMakeRange(0, src.length) documentAttributes:@{}];
        printf("rtf %lu bytes:\n%.*s\n---\n", rtf.length, (int)rtf.length, (const char *)rtf.bytes);
        NSDictionary *info = nil;
        NSAttributedString *back = [[NSAttributedString alloc] initWithRTF:rtf documentAttributes:&info];
        printf("read: %s type %s\n", back.string.UTF8String, [info[NSDocumentTypeDocumentAttribute] UTF8String]);
        [back enumerateAttributesInRange:NSMakeRange(0, back.length) options:0 usingBlock:^(NSDictionary *d, NSRange r, BOOL *stop) {
            printf("  %lu,%lu:", r.location, r.length);
            for (NSString *k in [d.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
                id v = d[k];
                if ([k isEqual:NSFontAttributeName]) printf(" %s=%s/%g", k.UTF8String, [v fontName].UTF8String, [v pointSize]);
                else if ([k isEqual:NSParagraphStyleAttributeName]) { NSParagraphStyle *p = v; printf(" P=%ld,%g,%g,%g,%g,%g tabs %lu", (long)p.alignment, p.lineSpacing, p.paragraphSpacing, p.firstLineHeadIndent, p.headIndent, p.tailIndent, p.tabStops.count); }
                else if ([v isKindOfClass:[NSURL class]]) printf(" %s=%s", k.UTF8String, [v absoluteString].UTF8String);
                else if ([v isKindOfClass:[NSShadow class]]) printf(" %s=%g,%g,%g", k.UTF8String, [v shadowOffset].width, [v shadowOffset].height, [v shadowBlurRadius]);
                else if ([v isKindOfClass:[NSNumber class]]) printf(" %s=%g", k.UTF8String, [v doubleValue]);
                else printf(" %s", k.UTF8String);
            }
            printf("\n");
        }];
    }
    } return 0; }
