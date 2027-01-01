/* TextKit 2 as a program sees it: NSTextContentStorage, NSTextLayoutManager, fragments, line fragments, segments, selections, navigation, pixels.
 * Built against the AppKit headers and linked with AppKit (Apple's) or with our libUIFoundation.dylib only (-DOURS); same output. */
#import <AppKit/AppKit.h>
#ifdef OURS
__attribute__((objc_runtime_name("NSGraphicsContext")))
@interface ProbeContext : NSObject @end
@implementation ProbeContext
+ (id)currentContext { return nil; }
@end
#define Current(c)
#else
#define Current(c) NSGraphicsContext.currentContext = c ? [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES] : nil
#endif

#define W 240
#define H 160
static const char *R(NSRect r) { static char b[4][96]; static int i; i = (i + 1) % 4; snprintf(b[i], 96, "{%.6g %.6g %.6g %.6g}", r.origin.x, r.origin.y, r.size.width, r.size.height); return b[i]; }

static NSTextContentStorage *CS;
static long Off(id<NSTextLocation> l) { return l ? (long)[CS offsetFromLocation:CS.documentRange.location toLocation:l] : -1; }
static const char *T(NSTextRange *r) { static char b[6][48]; static int i; i = (i + 1) % 6; if (!r) return "nil"; snprintf(b[i], 48, "%ld..%ld", Off(r.location), Off(r.endLocation)); return b[i]; }
static NSTextRange *Range(long a, long b) {
    id<NSTextLocation> s = [CS locationFromLocation:CS.documentRange.location withOffset:a], e = [CS locationFromLocation:CS.documentRange.location withOffset:b];
    return [[NSTextRange alloc] initWithLocation:s endLocation:e];
}
static const char *Esc(NSString *s) {
    return [[[s stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"] stringByReplacingOccurrencesOfString:@"\t" withString:@"\\t"] UTF8String];
}

static void Elements(NSString *what) {
    printf("== elements %s: document %s\n", what.UTF8String, T(CS.documentRange));
    [CS enumerateTextElementsFromLocation:nil options:0 usingBlock:^BOOL(NSTextElement *e) {
        NSTextParagraph *p = (id)e;
        printf("  %s %s content %s separator %s '%s'\n", NSStringFromClass(e.class).UTF8String, T(e.elementRange), T(p.paragraphContentRange), T(p.paragraphSeparatorRange), Esc(p.attributedString.string));
        return YES;
    }];
}

static void Fragments(NSTextLayoutManager *lm, const char *what) {
    printf("== %s\n", what);
    [lm ensureLayoutForRange:lm.documentRange];
    id<NSTextLocation> end = [lm enumerateTextLayoutFragmentsFromLocation:nil options:NSTextLayoutFragmentEnumerationOptionsEnsuresLayout usingBlock:^BOOL(NSTextLayoutFragment *f) {
        printf("  fragment %s state %ld frame %s surface %s\n", T(f.rangeInElement), (long)f.state, R(f.layoutFragmentFrame), R(f.renderingSurfaceBounds));
        for (NSTextLineFragment *l in f.textLineFragments) {
            NSRange c = l.characterRange;
            printf("    line %lu,%lu bounds %s origin %.6g %.6g length %lu", c.location, c.length, R(l.typographicBounds), l.glyphOrigin.x, l.glyphOrigin.y, l.attributedString.length);
            CGPoint a = [l locationForCharacterAtIndex:c.location], m = [l locationForCharacterAtIndex:c.location + c.length / 2], z = [l locationForCharacterAtIndex:NSMaxRange(c)];
            printf(" at %.6g,%.6g %.6g,%.6g %.6g,%.6g idx %ld %ld %ld\n", a.x, a.y, m.x, m.y, z.x, z.y, (long)[l characterIndexForPoint:CGPointMake(-5, 3)],
                   (long)[l characterIndexForPoint:CGPointMake(30, 3)], (long)[l characterIndexForPoint:CGPointMake(900, 3)]);
        }
        return YES;
    }];
    printf("  end %ld usage %s\n", Off(end), R(lm.usageBoundsForTextContainer));
}

static void Queries(NSTextLayoutManager *lm) {
    for (NSValue *v in @[[NSValue valueWithPoint:NSMakePoint(0, 0)], [NSValue valueWithPoint:NSMakePoint(30, 20)], [NSValue valueWithPoint:NSMakePoint(500, 40)],
                         [NSValue valueWithPoint:NSMakePoint(10, 500)], [NSValue valueWithPoint:NSMakePoint(10, -5)]]) {
        NSPoint p = v.pointValue;
        NSTextLayoutFragment *f = [lm textLayoutFragmentForPosition:p];
        printf("  position %g,%g: %s\n", p.x, p.y, T(f.rangeInElement));
    }
    long n = Off(lm.documentRange.endLocation);
    for (NSNumber *at in @[@0, @10, @(n / 2), @(n)]) {
        if (at.longValue > n) continue;
        id<NSTextLocation> loc = [CS locationFromLocation:CS.documentRange.location withOffset:at.longValue];
        NSTextLayoutFragment *f = [lm textLayoutFragmentForLocation:loc];
        printf("  location %ld: fragment %s\n", at.longValue, T(f.rangeInElement));
    }
    for (NSArray *p in @[@[@0, @0], @[@4, @4], @[@4, @12], @[@50, @75], @[@(n - 3), @(n)], @[@(n), @(n)]]) {
        long a = [p[0] longValue], b = [p[1] longValue];
        if (b > n || a < 0) continue;
        for (int type = 0; type < 3; type++) {
            printf("  segments %ld..%ld type %d:", a, b, type);
            [lm enumerateTextSegmentsInRange:Range(a, b) type:type options:0 usingBlock:^BOOL(NSTextRange *r, CGRect frame, CGFloat baseline, NSTextContainer *tc) {
                printf(" [%s %s %.6g]", T(r), R(frame), baseline);
                return YES;
            }];
            printf("\n");
        }
    }
}

static void Selections(NSTextLayoutManager *lm) {
    NSTextSelectionNavigation *nav = lm.textSelectionNavigation;
    long n = Off(lm.documentRange.endLocation);
    static const char *dirs[] = { "forward", "backward", "right", "left", "up", "down" };
    for (NSNumber *at in @[@0, @10, @40, @(n)]) {
        if (at.longValue > n) continue;
        NSTextSelection *s = [[NSTextSelection alloc] initWithRange:Range(at.longValue, at.longValue) affinity:NSTextSelectionAffinityDownstream granularity:NSTextSelectionGranularityCharacter];
        for (int d = 0; d < 6; d++) {
            printf("  from %ld %s:", at.longValue, dirs[d]);
            for (int dest = 0; dest <= NSTextSelectionNavigationDestinationDocument; dest++) {
                NSTextSelection *to = [nav destinationSelectionForTextSelection:s direction:d destination:dest extending:NO confined:NO];
                printf(" %s", to ? T(to.textRanges.firstObject) : "nil");
            }
            NSTextSelection *ext = [nav destinationSelectionForTextSelection:s direction:d destination:NSTextSelectionNavigationDestinationWord extending:YES confined:NO];
            printf(" ext %s\n", ext ? T(ext.textRanges.firstObject) : "nil");
        }
    }
    for (NSNumber *g in @[@0, @1, @2, @3, @4]) {
        NSTextSelection *s = [[NSTextSelection alloc] initWithRange:Range(8, 8) affinity:NSTextSelectionAffinityDownstream granularity:NSTextSelectionGranularityCharacter];
        NSTextSelection *to = [nav textSelectionForSelectionGranularity:g.integerValue enclosingTextSelection:s];
        printf("  granularity %ld: %s %ld\n", g.longValue, T(to.textRanges.firstObject), (long)to.granularity);
    }
    for (NSValue *v in @[[NSValue valueWithPoint:NSMakePoint(30, 8)], [NSValue valueWithPoint:NSMakePoint(500, 20)], [NSValue valueWithPoint:NSMakePoint(10, 500)]]) {
        NSArray *a = [nav textSelectionsInteractingAtPoint:v.pointValue inContainerAtLocation:lm.documentRange.location anchors:@[] modifiers:0 selecting:NO bounds:CGRectMake(0, 0, 200, 1000)];
        NSTextSelection *s = a.firstObject;
        printf("  interact %g,%g: %lu %s affinity %ld\n", v.pointValue.x, v.pointValue.y, a.count, T(s.textRanges.firstObject), (long)s.affinity);
    }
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
    uint32_t h = 2166136261u; long ink = 0;
    for (int i = 0; i < W * H * 4; i += 4) { for (int k = 0; k < 3; k++) h = (h ^ px[i + k]) * 16777619u; ink += 765 - px[i] - px[i + 1] - px[i + 2]; }
    printf("  draw: ink %ld hash %08x\n", ink, h);
}

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IONBF, 0);
    NSFont *helv = [NSFont fontWithName:@"Helvetica" size:13], *big = [NSFont fontWithName:@"Times-Roman" size:24];
    NSString *para = @"The quick brown fox jumps over the lazy dog and keeps running.\nSecond paragraph here.\nThird.";

    NSTextContentStorage *cs = [NSTextContentStorage new];
    CS = cs;
    printf("new: storage %s string %s elements %lu managers %lu primary %d sync %d %d range %s\n", cs.textStorage ? NSStringFromClass(cs.textStorage.class).UTF8String : "nil",
           cs.attributedString ? "set" : "nil", [cs textElementsForRange:cs.documentRange].count, cs.textLayoutManagers.count, cs.primaryTextLayoutManager != nil,
           cs.automaticallySynchronizesTextLayoutManagers, cs.automaticallySynchronizesToBackingStore, T(cs.documentRange));
    NSTextLayoutManager *lm = [NSTextLayoutManager new];
    printf("new manager: leading %d hyphen %d suspicious %d selections %lu navigation %d usage %s range %s\n", lm.usesFontLeading, lm.usesHyphenation, lm.limitsLayoutForSuspiciousContents,
           lm.textSelections.count, lm.textSelectionNavigation != nil, R(lm.usageBoundsForTextContainer), lm.documentRange ? "set" : "nil");
    NSTextContainer *tc = [[NSTextContainer alloc] initWithSize:NSMakeSize(200, 1000)];
    lm.textContainer = tc;
    [cs addTextLayoutManager:lm];
    printf("wired: %d %d %d primary %d viewport %d %d\n", lm.textContentManager == cs, cs.textLayoutManagers.count == 1, tc.textLayoutManager == lm,
           cs.primaryTextLayoutManager == lm, lm.textViewportLayoutController != nil, tc.layoutManager == nil);
    [cs performEditingTransactionUsingBlock:^{
        printf("in transaction %d\n", cs.hasEditingTransaction);
        [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:para attributes:@{NSFontAttributeName: helv}]];
    }];
    printf("storage %s observer %d transaction %d attributed %lu\n", NSStringFromClass(cs.textStorage.class).UTF8String, cs.textStorage.textStorageObserver == (id)cs,
           cs.hasEditingTransaction, cs.attributedString.length);
    Elements(@"plain");
    for (NSArray *r in @[@[@5, @5], @[@5, @70], @[@0, @63], @[@0, @92], @[@0, @70], @[@60, @92], @[@63, @86], @[@86, @92], @[@0, @1], @[@63, @63]]) {
        printf("elements for %s:", T(Range([r[0] longValue], [r[1] longValue])));
        for (NSTextElement *e in [cs textElementsForRange:Range([r[0] longValue], [r[1] longValue])]) printf(" %s", T(e.elementRange));
        printf("\n");
    }
    printf("reverse from end:");
    [cs enumerateTextElementsFromLocation:cs.documentRange.endLocation options:NSTextContentManagerEnumerationOptionsReverse usingBlock:^BOOL(NSTextElement *e) {
        printf(" %s", T(e.elementRange));
        return YES;
    }];
    printf("\nreverse from 70:");
    [cs enumerateTextElementsFromLocation:Range(70, 70).location options:NSTextContentManagerEnumerationOptionsReverse usingBlock:^BOOL(NSTextElement *e) { printf(" %s", T(e.elementRange)); return YES; }];
    printf("\nfrom 70:");
    [cs enumerateTextElementsFromLocation:Range(70, 70).location options:0 usingBlock:^BOOL(NSTextElement *e) { printf(" %s", T(e.elementRange)); return YES; }];
    printf("\nbeyond %d %d\n", [cs locationFromLocation:cs.documentRange.location withOffset:-1] == nil, [cs locationFromLocation:cs.documentRange.endLocation withOffset:1] == nil);

    NSTextRange *a = Range(2, 8), *b = Range(8, 12), *c = Range(5, 10), *e = Range(8, 8);
    printf("ranges: %d %d %d %d contains %d %d %d %d union %s %s inter %s %s %s empty %d equal %d\n", [a intersectsWithTextRange:b], [a intersectsWithTextRange:c], [a intersectsWithTextRange:e],
           [e intersectsWithTextRange:a], [a containsLocation:e.location], [a containsRange:e], [a containsRange:a], [b containsRange:e],
           T([a textRangeByFormingUnionWithTextRange:b]), T([a textRangeByFormingUnionWithTextRange:Range(20, 22)]),
           T([a textRangeByIntersectingWithTextRange:b]), T([a textRangeByIntersectingWithTextRange:c]), T([a textRangeByIntersectingWithTextRange:Range(20, 22)]),
           e.isEmpty, [a isEqual:Range(2, 8)]);
    printf("inverted %d\n", [[NSTextRange alloc] initWithLocation:b.endLocation endLocation:b.location] == nil);

    Fragments(lm, "plain");
    Queries(lm);
    Selections(lm);
    Draw(lm);
    [cs performEditingTransactionUsingBlock:^{ [cs.textStorage addAttribute:NSFontAttributeName value:big range:NSMakeRange(4, 11)]; }];
    Fragments(lm, "mixed fonts");
    NSMutableParagraphStyle *p = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
    p.lineSpacing = 3; p.paragraphSpacing = 5; p.paragraphSpacingBefore = 4; p.firstLineHeadIndent = 12; p.headIndent = 6; p.tailIndent = -10;
    [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:para attributes:@{NSFontAttributeName: helv, NSParagraphStyleAttributeName: p}]];
    Fragments(lm, "spaced");
    Queries(lm);
    Draw(lm);
    for (int al = 0; al < 3; al++) {
        NSMutableParagraphStyle *q = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
        q.alignment = al == 0 ? NSTextAlignmentCenter : al == 1 ? NSTextAlignmentRight : NSTextAlignmentJustified;
        [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:para attributes:@{NSFontAttributeName: helv, NSParagraphStyleAttributeName: q}]];
        Fragments(lm, al == 0 ? "centre" : al == 1 ? "right" : "justified");
        Draw(lm);
    }
    [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:@"short\n" attributes:@{NSFontAttributeName: helv}]];
    Elements(@"trailing newline");
    Fragments(lm, "trailing newline");
    Queries(lm);
    [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:@"" attributes:@{}]];
    Elements(@"empty");
    Fragments(lm, "empty");
    [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:@"no font, crlf\r\nand u2028\u2028break\u2029par" attributes:@{}]];
    Elements(@"separators");
    Fragments(lm, "separators");
    tc.size = NSMakeSize(120, 40);
    [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:para attributes:@{NSFontAttributeName: helv}]];
    Fragments(lm, "small container");
    tc.size = NSMakeSize(200, 0);
    tc.lineFragmentPadding = 0;
    tc.maximumNumberOfLines = 2;
    Fragments(lm, "two lines");
    tc.maximumNumberOfLines = 0;
    lm.usesFontLeading = NO;
    [cs.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:@"Monaco leading\nsecond" attributes:@{NSFontAttributeName: [NSFont fontWithName:@"Monaco" size:13]}]];
    Fragments(lm, "no leading");
    cs.attributedString = [[NSAttributedString alloc] initWithString:@"set through attributedString" attributes:@{NSFontAttributeName: helv}];
    printf("after set attributedString: storage %d %lu\n", cs.textStorage == nil, cs.textStorage.length);
    Fragments(lm, "attributedString");

    NSTextParagraph *lone = [[NSTextParagraph alloc] initWithAttributedString:[[NSAttributedString alloc] initWithString:@"alone\n"]];
    printf("lone paragraph: range %d content %d manager %d represented %d\n", lone.elementRange == nil, lone.paragraphContentRange == nil, lone.textContentManager == nil, lone.isRepresentedElement);
    NSTextLayoutFragment *lf = [[NSTextLayoutFragment alloc] initWithTextElement:lone range:nil];
    printf("lone fragment: state %ld lines %lu frame %s manager %d\n", (long)lf.state, lf.textLineFragments.count, R(lf.layoutFragmentFrame), lf.textLayoutManager == nil);
    NSTextLineFragment *ll = [[NSTextLineFragment alloc] initWithString:@"lone line" attributes:@{NSFontAttributeName: helv} range:NSMakeRange(0, 9)];
    printf("lone line: %lu,%lu bounds %s origin %g %g at %g\n", ll.characterRange.location, ll.characterRange.length, R(ll.typographicBounds), ll.glyphOrigin.x, ll.glyphOrigin.y, [ll locationForCharacterAtIndex:4].x);
} return 0; }
