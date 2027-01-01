/* Text tables in TextKit 1: column widths, spans, vertical alignment, heights, margins, block rectangles, backgrounds and borders.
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
__attribute__((objc_runtime_name("NSColor")))
@interface ProbeColor : NSObject <NSCopying> { @public CGFloat r, g, b; } @end
@implementation ProbeColor
- (id)copyWithZone:(NSZone *)z { return self; }
- (CGColorRef)CGColor { static CGColorSpaceRef s; if (!s) s = CGColorSpaceCreateDeviceRGB(); CGFloat v[4] = {r, g, b, 1}; return (CGColorRef)CFAutorelease(CGColorCreate(s, v)); }
@end
static id Color(CGFloat r, CGFloat g, CGFloat b) { ProbeColor *c = [ProbeColor new]; c->r = r; c->g = g; c->b = b; return c; }
#else
static void Use(CGContextRef c) { NSGraphicsContext.currentContext = c ? [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES] : nil; }
static id Color(CGFloat r, CGFloat g, CGFloat b) { return [NSColor colorWithDeviceRed:r green:g blue:b alpha:1]; }
#endif

#define W 340
#define H 200
static NSFont *Helv;
static const char *R(NSRect r) { static char b[4][96]; static int i; i = (i + 1) % 4; snprintf(b[i], 96, "{%.6g %.6g %.6g %.6g}", r.origin.x, r.origin.y, r.size.width, r.size.height); return b[i]; }

static void Colors(const uint8_t *px) {      /* the box and the pixel count of each colour */
    uint32_t col[12]; int n = 0, box[12][5];
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
        const uint8_t *p = px + 4 * (y * W + x);
        uint32_t c = p[0] << 16 | p[1] << 8 | p[2];
        if (c == 0xffffff) continue;
        int i = 0;
        while (i < n && col[i] != c) i++;
        if (i == n) { if (n == 12) continue; col[n++] = c; box[i][0] = box[i][2] = x; box[i][1] = box[i][3] = y; box[i][4] = 0; }
        if (x < box[i][0]) box[i][0] = x;
        if (x > box[i][2]) box[i][2] = x;
        if (y > box[i][3]) box[i][3] = y;
        box[i][4]++;
    }
    for (int i = 0; i < n; i++) printf("    %06x x %d..%d y %d..%d n %d\n", col[i], box[i][0], box[i][2], box[i][1], box[i][3], box[i][4]);
}

typedef struct { int row, col, rows, cols; CGFloat width; int percent; int valign; CGFloat minHeight; const char *text; } Cell;

static void Show(const char *what, NSUInteger columns, const Cell *cells, int n, void (^style)(NSTextTableBlock *, int), void (^tableStyle)(NSTextTable *)) {
    printf("== %s\n", what);
    NSTextTable *table = [NSTextTable new];
    table.numberOfColumns = columns;
    if (tableStyle) tableStyle(table);
    NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:@"before\n" attributes:@{NSFontAttributeName: Helv}];
    NSMutableArray *blocks = [NSMutableArray array];
    for (int i = 0; i < n; i++) {
        NSTextTableBlock *b = [[NSTextTableBlock alloc] initWithTable:table startingRow:cells[i].row rowSpan:cells[i].rows startingColumn:cells[i].col columnSpan:cells[i].cols];
        if (cells[i].width) [b setContentWidth:cells[i].width type:cells[i].percent ? NSTextBlockPercentageValueType : NSTextBlockAbsoluteValueType];
        b.verticalAlignment = cells[i].valign;
        if (cells[i].minHeight) [b setValue:cells[i].minHeight type:NSTextBlockAbsoluteValueType forDimension:NSTextBlockMinimumHeight];
        if (style) style(b, i);
        [blocks addObject:b];
        NSMutableParagraphStyle *p = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
        p.textBlocks = @[b];
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"%s\n", cells[i].text]
                                   attributes:@{NSFontAttributeName: Helv, NSParagraphStyleAttributeName: p}]];
    }
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:@"after\n" attributes:@{NSFontAttributeName: Helv}]];
    NSTextStorage *ts = [[NSTextStorage alloc] initWithAttributedString:s];
    NSLayoutManager *lm = [NSLayoutManager new];
    NSTextContainer *tc = [[NSTextContainer alloc] initWithSize:NSMakeSize(300, 1000)];
    [lm addTextContainer:tc];
    [ts addLayoutManager:lm];
    [lm ensureLayoutForTextContainer:tc];
    printf("  glyphs %lu used %s\n", lm.numberOfGlyphs, R([lm usedRectForTextContainer:tc]));
    for (NSUInteger g = 0; g < lm.numberOfGlyphs; ) {
        NSRange line;
        NSRect f = [lm lineFragmentRectForGlyphAtIndex:g effectiveRange:&line], u = [lm lineFragmentUsedRectForGlyphAtIndex:g effectiveRange:NULL];
        NSPoint a = [lm locationForGlyphAtIndex:line.location];
        printf("  line %lu,%lu frag %s used %s first %.6g %.6g\n", line.location, line.length, R(f), R(u), a.x, a.y);
        if (!line.length) break;
        g = NSMaxRange(line);
    }
    NSUInteger at = 7;
    for (int i = 0; i < n; i++) {
        NSRange chars = [s rangeOfTextBlock:blocks[i] atIndex:at];
        NSRange glyphs = [lm glyphRangeForCharacterRange:chars actualCharacterRange:NULL];
        printf("  cell %d layout %s bounds %s\n", i, R([lm layoutRectForTextBlock:blocks[i] glyphRange:glyphs]), R([lm boundsRectForTextBlock:blocks[i] glyphRange:glyphs]));
        at = NSMaxRange(chars);
    }
    for (NSValue *v in @[[NSValue valueWithPoint:NSMakePoint(20, 26)], [NSValue valueWithPoint:NSMakePoint(200, 26)], [NSValue valueWithPoint:NSMakePoint(200, 45)]]) {   /* inside lines or beside them: in a gap of padding Apple's answers are not explained */
        NSPoint p = v.pointValue;
        printf("  point %g,%g: glyph %lu\n", p.x, p.y, [lm glyphIndexForPoint:p inTextContainer:tc]);
    }
    static uint8_t px[W * H * 4];
    memset(px, 255, sizeof px);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, W, H, 8, W * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextTranslateCTM(c, 0, H); CGContextScaleCTM(c, 1, -1);
    Use(c);
    NSRange all = [lm glyphRangeForTextContainer:tc];
    [lm drawBackgroundForGlyphRange:all atPoint:NSMakePoint(8, 6)];
    uint32_t h = 2166136261u; long ink = 0;
    for (int i = 0; i < W * H * 4; i += 4) { for (int k = 0; k < 3; k++) h = (h ^ px[i + k]) * 16777619u; ink += 765 - px[i] - px[i + 1] - px[i + 2]; }
    printf("  background: ink %ld hash %08x\n", ink, h);
    Colors(px);
    [lm drawGlyphsForGlyphRange:all atPoint:NSMakePoint(8, 6)];
    Use(NULL);
    h = 2166136261u; ink = 0;
    for (int i = 0; i < W * H * 4; i += 4) { for (int k = 0; k < 3; k++) h = (h ^ px[i + k]) * 16777619u; ink += 765 - px[i] - px[i + 1] - px[i + 2]; }
    printf("  draw: ink %ld hash %08x\n", ink, h);
    CGContextRelease(c); CGColorSpaceRelease(cs);
}

#define SHOW(name, cols, cells, style, table) Show(name, cols, cells, sizeof cells / sizeof *cells, style, table)
#define LONG "a longer cell whose text wraps inside the cell and wraps"

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IONBF, 0);
    Helv = [NSFont fontWithName:@"Helvetica" size:12];
    Cell plain[] = { {0,0,1,1, 0,0,0,0, "a"}, {0,1,1,1, 0,0,0,0, "b"}, {0,2,1,1, 0,0,0,0, "c"}, {1,0,1,1, 0,0,0,0, LONG}, {1,1,1,1, 0,0,0,0, "e"}, {1,2,1,1, 0,0,0,0, "f"} };
    SHOW("auto", 3, plain, nil, nil);
    Cell pc[] = { {0,0,1,1, 20,1,0,0, "a"}, {0,1,1,1, 30,1,0,0, "b"}, {1,0,1,1, 20,1,0,0, LONG}, {1,1,1,1, 30,1,0,0, "d"} };
    SHOW("percent under", 2, pc, nil, nil);
    Cell over[] = { {0,0,1,1, 70,1,0,0, "a"}, {0,1,1,1, 70,1,0,0, "b"}, {1,0,1,1, 70,1,0,0, LONG}, {1,1,1,1, 70,1,0,0, "d"} };
    SHOW("percent over", 2, over, nil, nil);
    void (^boxed)(NSTextTableBlock *, int) = ^(NSTextTableBlock *b, int i) {
        [b setWidth:1 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockBorder];
        [b setWidth:4 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockPadding];
        b.borderColor = Color(0, 0, 1);
        if (i & 1) b.backgroundColor = Color(1, 0.5, 0);
    };
    Cell full[] = { {0,0,1,1, 40,1,0,0, "a"}, {0,1,1,1, 60,1,0,0, "b"}, {1,0,1,1, 40,1,0,0, "c"}, {1,1,1,1, 60,1,0,0, LONG} };
    SHOW("percent boxed", 2, full, boxed, nil);
    SHOW("percent boxed collapse", 2, full, boxed, ^(NSTextTable *t) { t.collapsesBorders = YES; });
    SHOW("auto boxed", 3, plain, boxed, nil);
    SHOW("auto boxed collapse", 3, plain, boxed, ^(NSTextTable *t) { t.collapsesBorders = YES; });
    Cell abs_[] = { {0,0,1,1, 50,0,0,0, "a"}, {0,1,1,1, 0,0,0,0, "b"}, {0,2,1,1, 90,0,0,0, "c"}, {1,0,1,1, 50,0,0,0, LONG}, {1,1,1,1, 0,0,0,0, LONG}, {1,2,1,1, 90,0,0,0, "f"} };
    SHOW("absolute and auto", 3, abs_, boxed, nil);
    Cell wide[] = { {0,0,1,1, 250,0,0,0, "a"}, {0,1,1,1, 250,0,0,0, "b"} };
    SHOW("absolute over", 2, wide, nil, nil);
    Cell spans[] = { {0,0,1,2, 0,0,0,0, "spans two columns"}, {0,2,1,1, 0,0,0,0, "c"}, {1,0,1,1, 0,0,0,0, "d"}, {1,1,1,2, 0,0,0,0, LONG}, {2,0,1,3, 0,0,0,0, "all three"} };
    SHOW("column spans", 3, spans, boxed, nil);
    Cell rows[] = { {0,0,2,1, 0,0,0,0, "two rows"}, {0,1,1,1, 0,0,0,0, LONG}, {0,2,1,1, 0,0,0,0, "c"}, {1,1,1,1, 0,0,0,0, "e"}, {1,2,1,1, 0,0,0,0, "f"}, {2,0,1,1, 0,0,0,0, "g"}, {2,1,2,2, 0,0,0,0, "block"}, {3,0,1,1, 0,0,0,0, "h"} };
    SHOW("row spans", 3, rows, boxed, nil);
    Cell tall[] = { {0,0,3,1, 0,0,0,0, LONG "\nand more\nand more\nand more\nand more"}, {0,1,1,1, 0,0,0,0, "b"}, {1,1,1,1, 0,0,0,0, "c"}, {2,1,1,1, 0,0,0,0, "d"} };
    SHOW("tall row span", 2, tall, boxed, nil);
    Cell va[] = { {0,0,1,1, 0,0,0,0, LONG}, {0,1,1,1, 0,0,1,0, "middle"}, {0,2,1,1, 0,0,2,0, "bottom"}, {0,3,1,1, 0,0,3,0, "base"} };
    SHOW("vertical alignment", 4, va, boxed, nil);
    SHOW("vertical alignment plain", 4, va, nil, nil);
    Cell high[] = { {0,0,1,1, 0,0,0,40, "min 40"}, {0,1,1,1, 0,0,1,0, "middle"}, {1,0,1,1, 0,0,0,0, "c"}, {1,1,1,1, 0,0,0,0, "d"} };
    SHOW("minimum height", 2, high, boxed, nil);
    Cell two[] = { {0,0,1,1, 0,0,0,0, "a"}, {0,1,1,1, 0,0,0,0, "b"} };
    SHOW("margins", 2, two, ^(NSTextTableBlock *b, int i) {
        [b setWidth:3 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockMargin];
        [b setWidth:2 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockBorder];
        [b setWidth:5 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockPadding edge:NSRectEdgeMinY];
        [b setWidth:2 type:NSTextBlockPercentageValueType forLayer:NSTextBlockPadding edge:NSRectEdgeMinX];
        b.borderColor = Color(0, 0.5, 0); b.backgroundColor = Color(0.5, 0.5, 0.5);
    }, nil);
    SHOW("table box", 2, two, nil, ^(NSTextTable *t) {
        [t setWidth:2 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockBorder];
        [t setWidth:6 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockMargin];
        [t setWidth:3 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockPadding];
        t.borderColor = Color(1, 0, 0); t.backgroundColor = Color(0.9, 0.9, 0.9);
    });
    SHOW("table width", 2, two, boxed, ^(NSTextTable *t) { [t setContentWidth:50 type:NSTextBlockPercentageValueType]; });
} return 0; }
