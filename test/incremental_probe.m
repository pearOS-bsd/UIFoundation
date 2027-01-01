/* Non-contiguous layout of TextKit 1, and of TextKit 2: rendering attributes, layout on demand, what an edit invalidates, navigation.
 * Built against the AppKit headers and linked with AppKit (Apple's) or with our libUIFoundation.dylib only (-DOURS); same output. */
#import <AppKit/AppKit.h>

#ifdef OURS
__attribute__((objc_runtime_name("NSColor")))
@interface ProbeColor : NSObject <NSCopying> { @public CGFloat r, g, b; } @end
@implementation ProbeColor
- (id)copyWithZone:(NSZone *)z { return self; }
- (BOOL)isEqual:(id)o { ProbeColor *c = o; return [c isKindOfClass:[ProbeColor class]] && c->r == r && c->g == g && c->b == b; }
- (NSUInteger)hash { return (NSUInteger)(r * 4 + g * 2 + b); }
- (CGColorRef)CGColor { static CGColorSpaceRef s; if (!s) s = CGColorSpaceCreateDeviceRGB(); CGFloat v[4] = {r, g, b, 1}; return (CGColorRef)CFAutorelease(CGColorCreate(s, v)); }
@end
static id Color(CGFloat r, CGFloat g, CGFloat b) { ProbeColor *c = [ProbeColor new]; c->r = r; c->g = g; c->b = b; return c; }
__attribute__((objc_runtime_name("NSGraphicsContext")))
@interface ProbeContext : NSObject @end
@implementation ProbeContext
+ (id)currentContext { return nil; }
@end
#define Current(c)
#else
static id Color(CGFloat r, CGFloat g, CGFloat b) { return [NSColor colorWithDeviceRed:r green:g blue:b alpha:1]; }
#define Current(c) NSGraphicsContext.currentContext = c ? [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES] : nil
#endif

#define W 240
#define H 100
static const char *R(NSRect r) { static char b[4][96]; static int i; i = (i + 1) % 4; snprintf(b[i], 96, "{%.6g %.6g %.6g %.6g}", r.origin.x, r.origin.y, r.size.width, r.size.height); return b[i]; }
static NSTextContentStorage *CS;
static long Off(id<NSTextLocation> l) { return l ? (long)[CS offsetFromLocation:CS.documentRange.location toLocation:l] : -1; }
static const char *T(NSTextRange *r) { static char b[6][48]; static int i; i = (i + 1) % 6; if (!r) return "nil"; snprintf(b[i], 48, "%ld..%ld", Off(r.location), Off(r.endLocation)); return b[i]; }
static id<NSTextLocation> At(long a) { return [CS locationFromLocation:CS.documentRange.location withOffset:a]; }
static NSTextRange *Range(long a, long b) { return [[NSTextRange alloc] initWithLocation:At(a) endLocation:At(b)]; }

static void Attributes(NSTextLayoutManager *lm, long from, BOOL reverse) {
    printf("  rendering from %ld reverse %d:", from, reverse);
    [lm enumerateRenderingAttributesFromLocation:At(from) reverse:reverse usingBlock:^BOOL(NSTextLayoutManager *m, NSDictionary *a, NSTextRange *r) {
        printf(" [%s", T(r));
        for (NSString *k in [a.allKeys sortedArrayUsingSelector:@selector(compare:)]) printf(" %s", k.UTF8String);
        printf("]");
        return YES;
    }];
    printf("\n");
}

static void Draw(NSTextLayoutManager *lm) {
    static uint8_t px[W * H * 4];
    memset(px, 255, sizeof px);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, W, H, 8, W * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextTranslateCTM(c, 0, H); CGContextScaleCTM(c, 1, -1);
    Current(c);
    [lm enumerateTextLayoutFragmentsFromLocation:nil options:NSTextLayoutFragmentEnumerationOptionsEnsuresLayout usingBlock:^BOOL(NSTextLayoutFragment *f) {
        CGRect r = f.layoutFragmentFrame;
        [f drawAtPoint:CGPointMake(8 + r.origin.x, 6 + r.origin.y) inContext:c];
        return YES;
    }];
    Current(NULL);
    CGContextRelease(c); CGColorSpaceRelease(cs);
    uint32_t h = 2166136261u; long ink = 0, red = 0;
    int x0 = W, y0 = H, x1 = 0, y1 = 0; long yellow = 0;
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { const uint8_t *p = px + 4 * (y * W + x);
        if (p[0] > 200 && p[1] > 200 && p[2] < 80) { yellow++; if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; } }
    printf("  yellow %ld in %d..%d x %d..%d\n", yellow, x0, x1, y0, y1);
    for (int i = 0; i < W * H * 4; i += 4) { for (int k = 0; k < 3; k++) h = (h ^ px[i + k]) * 16777619u; ink += 765 - px[i] - px[i + 1] - px[i + 2]; red += px[i] > px[i + 2] + 40; }
    printf("  draw: ink %ld red %ld hash %08x\n", ink, red, h);
}

static void Fragments(NSTextLayoutManager *lm, NSMutableArray *seen, NSTextLayoutFragmentEnumerationOptions options, int limit) {
    __block int n = 0;
    [lm enumerateTextLayoutFragmentsFromLocation:nil options:options usingBlock:^BOOL(NSTextLayoutFragment *f) {
        NSUInteger known = [seen indexOfObjectIdenticalTo:f];
        if (known == NSNotFound) { known = seen.count; [seen addObject:f]; printf("  new"); } else printf("  old");
        printf(" %lu %s state %ld frame %s lines %lu\n", known, T(f.rangeInElement), (long)f.state, R(f.layoutFragmentFrame), f.textLineFragments.count);
        return ++n < limit;
    }];
}

static void Navigate(NSTextLayoutManager *lm, long n, const long *froms, int count) {
    NSTextSelectionNavigation *nav = lm.textSelectionNavigation;
    static const char *dirs[] = { "forward", "backward", "right", "left", "up", "down" };
    for (int i = 0; i < count; i++) {
        long at = froms[i];
        NSTextSelection *s = [[NSTextSelection alloc] initWithRange:Range(at, at) affinity:NSTextSelectionAffinityDownstream granularity:NSTextSelectionGranularityCharacter];
        for (int d = 0; d < 6; d++) {
            printf("  from %ld %s:", at, dirs[d]);
            for (int dest = 0; dest <= NSTextSelectionNavigationDestinationDocument; dest++) {
                NSTextSelection *to = [nav destinationSelectionForTextSelection:s direction:d destination:dest extending:NO confined:NO];
                if (to) printf(" %s/%ld", T(to.textRanges.firstObject), (long)to.affinity); else printf(" nil");
            }
            NSTextSelection *ext = [nav destinationSelectionForTextSelection:s direction:d destination:NSTextSelectionNavigationDestinationCharacter extending:YES confined:NO];
            NSTextSelection *back = ext ? [nav destinationSelectionForTextSelection:ext direction:d ^ 1 destination:NSTextSelectionNavigationDestinationCharacter extending:YES confined:NO] : nil;
            NSTextSelection *more = ext ? [nav destinationSelectionForTextSelection:ext direction:d destination:NSTextSelectionNavigationDestinationCharacter extending:YES confined:NO] : nil;
            NSTextSelection *conf = [nav destinationSelectionForTextSelection:s direction:d destination:NSTextSelectionNavigationDestinationCharacter extending:NO confined:YES];
            printf(" ext %s back %s more %s conf %s\n", ext ? T(ext.textRanges.firstObject) : "nil", back ? T(back.textRanges.firstObject) : "nil",
                   more ? T(more.textRanges.firstObject) : "nil", conf ? T(conf.textRanges.firstObject) : "nil");
        }
    }
    /* up and down keep the column through a short line */
    NSTextSelection *s = [[NSTextSelection alloc] initWithRange:Range(25, 25) affinity:NSTextSelectionAffinityDownstream granularity:NSTextSelectionGranularityCharacter];
    printf("  column:");
    for (int i = 0; i < 10 && s; i++) {
        s = [nav destinationSelectionForTextSelection:s direction:i < 5 ? NSTextSelectionNavigationDirectionDown : NSTextSelectionNavigationDirectionUp
                                          destination:NSTextSelectionNavigationDestinationCharacter extending:NO confined:NO];
        printf(" %s %.6g", s ? T(s.textRanges.firstObject) : "nil", s.anchorPositionOffset);
    }
    printf("\n");
    NSTextSelection *span = [[NSTextSelection alloc] initWithRange:Range(5, 12) affinity:NSTextSelectionAffinityDownstream granularity:NSTextSelectionGranularityCharacter];
    for (int d = 0; d < 6; d++) {
        printf("  from 5..12 %s:", dirs[d]);
        for (int dest = 0; dest < 3; dest++) {
            NSTextSelection *to = [nav destinationSelectionForTextSelection:span direction:d destination:dest extending:NO confined:NO];
            NSTextSelection *ext = [nav destinationSelectionForTextSelection:span direction:d destination:dest extending:YES confined:NO];
            printf(" %s ext %s", to ? T(to.textRanges.firstObject) : "nil", ext ? T(ext.textRanges.firstObject) : "nil");
        }
        printf("\n");
    }
    for (int g = 0; g < 5; g++)
        for (NSNumber *at in @[@0, @3, @4, @(n > 44 ? 44 : n - 6), @(n)]) {
            NSTextSelection *from = [[NSTextSelection alloc] initWithRange:Range(at.longValue, at.longValue) affinity:NSTextSelectionAffinityDownstream granularity:NSTextSelectionGranularityCharacter];
            NSTextSelection *to = [nav textSelectionForSelectionGranularity:g enclosingTextSelection:from];
            printf("  granularity %d at %ld: %s\n", g, at.longValue, to ? T(to.textRanges.firstObject) : "nil");
        }
    NSTextSelection *anchor = [[NSTextSelection alloc] initWithRange:Range(10, 14) affinity:NSTextSelectionAffinityDownstream granularity:NSTextSelectionGranularityCharacter];
    for (NSValue *v in @[[NSValue valueWithPoint:NSMakePoint(5, 8)], [NSValue valueWithPoint:NSMakePoint(63, 8)], [NSValue valueWithPoint:NSMakePoint(130, 36)]])
        for (int modifiers = 0; modifiers < 3; modifiers++)
            for (int selecting = 0; selecting < 2; selecting++)
                for (int anchored = 0; anchored < 2; anchored++) {
                    NSArray *a = [nav textSelectionsInteractingAtPoint:v.pointValue inContainerAtLocation:lm.documentRange.location anchors:anchored ? @[anchor] : @[]
                                                             modifiers:modifiers selecting:selecting bounds:CGRectMake(0, 0, 200, 1000)];
                    NSTextSelection *x = a.firstObject;
                    printf("  interact %g,%g mod %d selecting %d anchored %d: %lu %s affinity %ld granularity %ld transient %d offset %.6g\n", v.pointValue.x, v.pointValue.y, modifiers,
                           selecting, anchored, a.count, T(x.textRanges.firstObject), (long)x.affinity, (long)x.granularity, x.isTransient, x.anchorPositionOffset);
                }
}

static NSLayoutManager *Long(NSTextContainer **out, NSTextStorage **store, NSFont *font) {
    NSMutableString *s = [NSMutableString string];
    for (int i = 0; i < 400; i++) [s appendFormat:@"line number %d of a long document\n", i];
    NSTextStorage *ts = [[NSTextStorage alloc] initWithString:s attributes:@{NSFontAttributeName: font}];
    NSLayoutManager *lm = [NSLayoutManager new];
    lm.allowsNonContiguousLayout = YES;
    NSTextContainer *tc = [[NSTextContainer alloc] initWithSize:NSMakeSize(300, 1e7)];
    [lm addTextContainer:tc];
    [ts addLayoutManager:lm];
    *out = tc; *store = ts;
    return lm;
}
static void State(const char *what, NSLayoutManager *lm, NSTextContainer *tc) {
    printf("  %s: has %d unlaid char %lu glyph %lu used %s extra %s\n", what, lm.hasNonContiguousLayout, lm.firstUnlaidCharacterIndex, lm.firstUnlaidGlyphIndex,
           R([lm usedRectForTextContainer:tc]), R(lm.extraLineFragmentRect));
}
static void Line(NSLayoutManager *lm, NSUInteger g) {
    NSRange r;
    NSRect f = [lm lineFragmentRectForGlyphAtIndex:g effectiveRange:&r withoutAdditionalLayout:YES];
    printf("    glyph %lu without layout: %s %lu,%lu\n", g, R(f), r.location, r.length);
}

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IONBF, 0);
    NSFont *helv = [NSFont fontWithName:@"Helvetica" size:12];

    printf("== rendering attributes\n");
    NSTextContentStorage *cs = [NSTextContentStorage new];
    CS = cs;
    NSTextLayoutManager *tl = [NSTextLayoutManager new];
    NSTextContainer *t2 = [[NSTextContainer alloc] initWithSize:NSMakeSize(200, 1000)];
    tl.textContainer = t2;
    [cs addTextLayoutManager:tl];
    NSString *para = @"The quick brown fox jumps over the lazy dog and keeps running.\nSecond paragraph here.\nshort\nThe last paragraph of this text.";
    [cs performEditingTransactionUsingBlock:^{ [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:para attributes:@{NSFontAttributeName: helv}]]; }];
    Attributes(tl, 0, NO);
    [tl addRenderingAttribute:NSForegroundColorAttributeName value:Color(1, 0, 0) forTextRange:Range(4, 30)];
    [tl addRenderingAttribute:NSBackgroundColorAttributeName value:Color(1, 1, 0) forTextRange:Range(20, 45)];
    Attributes(tl, 0, NO); Attributes(tl, 25, NO); Attributes(tl, 100, YES); Attributes(tl, 25, YES);
    Draw(tl);
    [tl removeRenderingAttribute:NSForegroundColorAttributeName forTextRange:Range(0, 10)];
    Attributes(tl, 0, NO);
    [tl setRenderingAttributes:@{NSUnderlineStyleAttributeName: @1} forTextRange:Range(15, 25)];
    Attributes(tl, 0, NO);
    Draw(tl);
    printf("  storage untouched %lu\n", [cs.textStorage attributesAtIndex:20 effectiveRange:NULL].count);
    [cs performEditingTransactionUsingBlock:^{ [cs.textStorage replaceCharactersInRange:NSMakeRange(0, 0) withString:@"more "]; }];
    Attributes(tl, 0, NO);
    [tl invalidateRenderingAttributesForTextRange:Range(0, 40)];
    Attributes(tl, 0, NO);
    __block int asked = 0;
    tl.renderingAttributesValidator = ^(NSTextLayoutManager *m, NSTextLayoutFragment *f) {
        asked++;
        printf("  validator %s\n", T(f.rangeInElement));
        [m addRenderingAttribute:NSForegroundColorAttributeName value:Color(1, 0, 0) forTextRange:f.rangeInElement];
    };
    Draw(tl);
    Draw(tl);
    Attributes(tl, 0, NO);
    tl.renderingAttributesValidator = nil;

    printf("== layout on demand\n");
    [cs performEditingTransactionUsingBlock:^{ [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:para attributes:@{NSFontAttributeName: helv}]]; }];
    NSMutableArray *seen = [NSMutableArray array];
    printf(" without layout\n");
    Fragments(tl, seen, 0, 10);
    printf("  usage %s\n", R(tl.usageBoundsForTextContainer));
    [tl ensureLayoutForRange:Range(70, 72)];
    printf(" after 70\n");
    Fragments(tl, seen, 0, 10);
    printf("  usage %s\n", R(tl.usageBoundsForTextContainer));
    [tl ensureLayoutForRange:tl.documentRange];
    printf(" all\n");
    Fragments(tl, seen, 0, 10);
    [tl invalidateLayoutForRange:Range(70, 72)];
    printf(" invalidated 70\n");
    Fragments(tl, seen, 0, 10);
    printf("  usage %s\n", R(tl.usageBoundsForTextContainer));
    [tl ensureLayoutForRange:tl.documentRange];
    [cs performEditingTransactionUsingBlock:^{ [cs.textStorage replaceCharactersInRange:NSMakeRange(70, 0) withString:@"much longer text that wraps over another line or two "]; }];
    printf(" edited second\n");
    Fragments(tl, seen, 0, 10);
    printf(" ensured\n");
    Fragments(tl, seen, NSTextLayoutFragmentEnumerationOptionsEnsuresLayout, 10);
    [cs performEditingTransactionUsingBlock:^{ [cs.textStorage replaceCharactersInRange:NSMakeRange(0, 4) withString:@""]; }];
    printf(" edited first\n");
    Fragments(tl, seen, NSTextLayoutFragmentEnumerationOptionsEnsuresLayout, 10);

    printf("== navigation\n");
    [cs performEditingTransactionUsingBlock:^{ [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:para attributes:@{NSFontAttributeName: helv}]]; }];
    [tl ensureLayoutForRange:tl.documentRange];
    long froms[] = { 0, 5, 34, 62, 63, 86, 90, (long)para.length };
    Navigate(tl, para.length, froms, 8);
    printf("== right to left\n");
    NSString *mixed = @"abc \u05d0\u05d1\u05d2 \u05d3\u05d4 xyz\n\u05d0\u05d1\u05d2 \u05d3\u05d4\u05d5 abc def \u05d6\u05d7\nend";
    [cs performEditingTransactionUsingBlock:^{ [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:mixed attributes:@{NSFontAttributeName: helv}]]; }];
    [tl ensureLayoutForRange:tl.documentRange];
    long m[] = { 0, 3, 4, 5, 7, 14, 16, 18 };
    Navigate(tl, mixed.length, m, 8);
    printf("== non-contiguous\n");
    NSTextContainer *tc; NSTextStorage *ts;
    NSLayoutManager *lm = Long(&tc, &ts, helv);
    Line(lm, 8000);
    [lm ensureLayoutForCharacterRange:NSMakeRange(8000, 40)];
    printf("  has %d unlaid %lu\n", lm.hasNonContiguousLayout, lm.firstUnlaidCharacterIndex);
    Line(lm, 8000); Line(lm, 100); Line(lm, 12000);
    NSRange g = [lm glyphRangeForBoundingRectWithoutAdditionalLayout:NSMakeRect(0, 0, 300, 100) inTextContainer:tc];
    printf("  top glyphs without layout %lu,%lu\n", g.location, g.length);
    printf("  frag 8000 %s\n", R([lm lineFragmentRectForGlyphAtIndex:8000 effectiveRange:NULL]));
    printf("  frag 100 %s unlaid %lu\n", R([lm lineFragmentRectForGlyphAtIndex:100 effectiveRange:NULL]), lm.firstUnlaidCharacterIndex);
    [lm ensureLayoutForBoundingRect:NSMakeRect(0, 500, 300, 100) inTextContainer:tc];
    printf("  rect 500: unlaid %lu\n", lm.firstUnlaidCharacterIndex);
    [lm ensureLayoutForTextContainer:tc];
    State("all", lm, tc);
    [ts replaceCharactersInRange:NSMakeRange(8000, 0) withString:@"inserted text that is long enough to wrap onto a second line of this container\n"];
    printf("  edited: has %d unlaid %lu\n", lm.hasNonContiguousLayout, lm.firstUnlaidCharacterIndex);
    Line(lm, 100); Line(lm, 12000);
    State("asked", lm, tc);
    [lm invalidateLayoutForCharacterRange:NSMakeRange(2000, 100) actualCharacterRange:NULL];
    printf("  invalidated: has %d unlaid %lu\n", lm.hasNonContiguousLayout, lm.firstUnlaidCharacterIndex);
    Line(lm, 100); Line(lm, 2050); Line(lm, 12000);

} return 0; }
