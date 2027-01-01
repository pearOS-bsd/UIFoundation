/* Exclusion paths: -[NSTextContainer lineFragmentRectForProposedRect:...] and the lines of both layout managers round them.
 * Built against the AppKit headers and linked with AppKit (Apple's) or with our libUIFoundation.dylib only (-DOURS); same output. */
#import <AppKit/AppKit.h>

#ifdef OURS
__attribute__((objc_runtime_name("NSBezierPath")))
@interface ProbePath : NSObject <NSCopying> { @public CGPathRef path; } @end
@implementation ProbePath
- (id)copyWithZone:(NSZone *)z { return self; }
- (CGPathRef)CGPath { return path; }
@end
static id Path(CGPathRef p) { ProbePath *b = [ProbePath new]; b->path = p; return b; }
#else
static id Path(CGPathRef p) { return [NSBezierPath bezierPathWithCGPath:p]; }
#endif

static const char *R(NSRect r) { static char b[4][96]; static int i; i = (i + 1) % 4; snprintf(b[i], 96, "{%.6g %.6g %.6g %.6g}", r.origin.x, r.origin.y, r.size.width, r.size.height); return b[i]; }
static id Box(CGFloat x, CGFloat y, CGFloat w, CGFloat h) { return Path(CGPathCreateWithRect(CGRectMake(x, y, w, h), NULL)); }

static void Proposed(NSTextContainer *tc) {
    for (int y = -10; y <= 110; y += 10)
        for (NSValue *v in @[[NSValue valueWithRect:NSMakeRect(0, y, 300, 14)], [NSValue valueWithRect:NSMakeRect(110, y, 190, 14)]]) {
            NSRect remaining = NSMakeRect(-1, -1, -1, -1);
            NSRect r = [tc lineFragmentRectForProposedRect:v.rectValue atIndex:0 writingDirection:NSWritingDirectionLeftToRight remainingRect:&remaining];
            printf("  %s -> %s rest %s\n", R(v.rectValue), R(r), R(remaining));
        }
    NSRect remaining;
    NSRect r = [tc lineFragmentRectForProposedRect:NSMakeRect(0, 30, 300, 14) atIndex:0 writingDirection:NSWritingDirectionRightToLeft remainingRect:&remaining];
    printf("  right to left -> %s rest %s\n", R(r), R(remaining));
    r = [tc lineFragmentRectForProposedRect:NSMakeRect(-20, 95, 500, 30) atIndex:0 writingDirection:NSWritingDirectionLeftToRight remainingRect:&remaining];
    printf("  wide -> %s rest %s\n", R(r), R(remaining));
}

static void Show(const char *what, NSArray *paths) {
    printf("== %s\n", what);
    NSFont *helv = [NSFont fontWithName:@"Helvetica" size:12];
    NSMutableString *text = [NSMutableString string];
    for (int i = 0; i < 8; i++) [text appendString:@"The quick brown fox jumps over the lazy dog and keeps running. "];
    [text appendString:@"\nSecond paragraph here.\nThird."];
    NSTextContainer *tc = [[NSTextContainer alloc] initWithSize:NSMakeSize(300, 150)];
    tc.exclusionPaths = paths;
    printf("  paths %lu simple %d\n", tc.exclusionPaths.count, tc.isSimpleRectangularTextContainer);
    Proposed(tc);
    NSTextStorage *ts = [[NSTextStorage alloc] initWithString:text attributes:@{NSFontAttributeName: helv}];
    NSLayoutManager *lm = [NSLayoutManager new];
    [lm addTextContainer:tc];
    [ts addLayoutManager:lm];
    [lm ensureLayoutForTextContainer:tc];
    NSRange all = [lm glyphRangeForTextContainer:tc];
    printf("  glyphs %lu %lu used %s\n", lm.numberOfGlyphs, all.length, R([lm usedRectForTextContainer:tc]));
    for (NSUInteger g = 0; g < NSMaxRange(all); ) {
        NSRange line;
        NSRect f = [lm lineFragmentRectForGlyphAtIndex:g effectiveRange:&line], u = [lm lineFragmentUsedRectForGlyphAtIndex:g effectiveRange:NULL];
        NSPoint a = [lm locationForGlyphAtIndex:line.location];
        printf("  line %lu,%lu frag %s used %s first %.6g %.6g\n", line.location, line.length, R(f), R(u), a.x, a.y);
        g = NSMaxRange(line);
    }
    for (NSValue *v in @[[NSValue valueWithPoint:NSMakePoint(20, 20)], [NSValue valueWithPoint:NSMakePoint(250, 20)], [NSValue valueWithPoint:NSMakePoint(150, 60)]])
        printf("  point %g,%g: %lu\n", v.pointValue.x, v.pointValue.y, [lm glyphIndexForPoint:v.pointValue inTextContainer:tc]);

    NSTextContentStorage *cs = [NSTextContentStorage new];
    NSTextLayoutManager *tl = [NSTextLayoutManager new];
    NSTextContainer *t2 = [[NSTextContainer alloc] initWithSize:NSMakeSize(300, 150)];
    t2.exclusionPaths = paths;
    tl.textContainer = t2;
    [cs addTextLayoutManager:tl];
    [cs performEditingTransactionUsingBlock:^{ [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: helv}]]; }];
    [tl ensureLayoutForRange:tl.documentRange];
    [tl enumerateTextLayoutFragmentsFromLocation:nil options:NSTextLayoutFragmentEnumerationOptionsEnsuresLayout usingBlock:^BOOL(NSTextLayoutFragment *f) {
        printf("  fragment frame %s\n", R(f.layoutFragmentFrame));
        for (NSTextLineFragment *l in f.textLineFragments)
            printf("    %lu,%lu bounds %s origin %.6g %.6g\n", l.characterRange.location, l.characterRange.length, R(l.typographicBounds), l.glyphOrigin.x, l.glyphOrigin.y);
        return YES;
    }];
    printf("  usage %s\n", R(tl.usageBoundsForTextContainer));
}

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IONBF, 0);
    Show("none", @[]);
    Show("left box", @[Box(0, 10, 100, 40)]);
    Show("right box", @[Box(220, 0, 200, 35)]);
    Show("middle box", @[Box(100, 20, 60, 40)]);
    Show("two boxes", @[Box(60, 20, 40, 30), Box(180, 30, 40, 30)]);
    Show("whole width", @[Box(-5, 30, 320, 25)]);
    Show("narrow gaps", @[Box(8, 10, 280, 30)]);
    Show("circle", @[Path(CGPathCreateWithEllipseInRect(CGRectMake(100, 10, 100, 100), NULL))]);
    CGMutablePathRef t = CGPathCreateMutable();
    CGPathMoveToPoint(t, NULL, 0, 0); CGPathAddLineToPoint(t, NULL, 150, 90); CGPathAddLineToPoint(t, NULL, 0, 90); CGPathCloseSubpath(t);
    Show("triangle", @[Path(t)]);
} return 0; }
