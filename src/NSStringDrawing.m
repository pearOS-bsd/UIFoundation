/* NSStringDrawing.m -- measuring and drawing strings (UIFoundation's categories).  BSD-2-Clause, compiled with ARC.
 * The graphics context is AppKit's current one, found by name: UIFoundation is below AppKit. */
#import "UIFTypesetter.h"
#import "NSParagraphStyle.h"

@protocol UIFGraphicsContext
+ (id)currentContext;
- (CGContextRef)CGContext;
- (BOOL)isFlipped;
@end

@interface NSObject (UIFColor)
- (CGColorRef)CGColor;
@end

typedef enum { AtPoint, InRect } Place;

static CGRect Measure(NSAttributedString *s, CGSize size, NSStringDrawingOptions options, NSStringDrawingContext *context) {
    UIFLayout l = UIFLayoutString(s, size.width, size.height, options, context.maximumNumberOfLines);
    CGRect r = CGRectMake(0, 0, l.maxX - l.minX, l.height);
    if (!(options & NSStringDrawingUsesLineFragmentOrigin) && l.count) r.origin.y = l.lines[0].ascent - l.lines[0].height;
    UIFLayoutFree(&l);
    [context _setActualScaleFactor:1 totalBounds:r];
    return r;
}

static void Decorate(CGContextRef c, const UIFLine *line, CGPoint origin, CGFloat up) {
    for (id run in (__bridge NSArray *)CTLineGetGlyphRuns(line->line)) {
        CTRunRef r = (__bridge CTRunRef)run;
        NSDictionary *a = (__bridge NSDictionary *)CTRunGetAttributes(r);
        NSInteger under = [a[@"NSUnderline"] integerValue], strike = [a[@"NSStrikethrough"] integerValue];
        if (!under && !strike) continue;
        CTFontRef f = (__bridge CTFontRef)a[@"NSFont"];
        CGPoint p = CGPointZero;
        CTRunGetPositions(r, CFRangeMake(0, 1), &p);
        CGFloat w = CTRunGetTypographicBounds(r, CFRangeMake(0, 0), NULL, NULL, NULL);
        CGFloat t = MAX(1, floor(CTFontGetUnderlineThickness(f) + 0.5));
        CGContextSetFillColorWithColor(c, (__bridge CGColorRef)a[(__bridge NSString *)kCTForegroundColorAttributeName]);
        if (under) CGContextFillRect(c, CGRectMake(origin.x + p.x, origin.y + up * (floor(CTFontGetUnderlinePosition(f)) - t), w, up * t));
        if (strike) CGContextFillRect(c, CGRectMake(origin.x + p.x, origin.y + up * floor(CTFontGetXHeight(f) / 2), w, up * t));
    }
}

static void Draw(NSAttributedString *s, CGRect rect, Place place, NSStringDrawingOptions options, NSStringDrawingContext *context) {
    id<UIFGraphicsContext> g = [(Class<UIFGraphicsContext>)NSClassFromString(@"NSGraphicsContext") currentContext];
    CGContextRef c = [g CGContext];
    if (!c || !s.length) return;
    BOOL flipped = [g isFlipped], block = (options & NSStringDrawingUsesLineFragmentOrigin) != 0;
    CGSize size = place == AtPoint ? CGSizeZero : rect.size;
    /* a context that is not flipped draws the lines that start inside, cut at the bottom of the rectangle */
    BOOL partial = !flipped && block && !(options & NSStringDrawingTruncatesLastVisibleLine) && size.height > 0;
    UIFLayout l = UIFLayoutString(s, size.width, size.height, options | (partial ? UIFPartialLines : 0), context.maximumNumberOfLines);
    CGFloat up = flipped ? -1 : 1;
    CGContextSaveGState(c);
    CGContextSetTextMatrix(c, CGAffineTransformMakeScale(1, flipped ? -1 : 1));
    /* the top of the text block */
    CGFloat top = place == AtPoint ? rect.origin.y + (flipped ? 0 : l.height) : flipped ? rect.origin.y : CGRectGetMaxY(rect);
    NSParagraphStyle *style = [s attribute:@"NSParagraphStyle" atIndex:0 effectiveRange:NULL];
    if (place == InRect && size.width > 0 && (!block || style.lineBreakMode == NSLineBreakByClipping))
        CGContextClipToRect(c, CGRectMake(rect.origin.x, -1e5, size.width, 2e5));
    if (partial) CGContextClipToRect(c, CGRectMake(-1e5, rect.origin.y, 2e5, 2e5));
    for (NSUInteger i = 0; i < l.count; i++) {
        const UIFLine *line = &l.lines[i];
        CGPoint p = { rect.origin.x + line->x, block ? top - up * (line->top + line->ascent) : rect.origin.y };
        for (id run in (__bridge NSArray *)CTLineGetGlyphRuns(line->line)) {
            NSDictionary *a = (__bridge NSDictionary *)CTRunGetAttributes((__bridge CTRunRef)run);
            id background = a[@"NSBackgroundColor"];
            if ([background respondsToSelector:@selector(CGColor)]) {
                CGPoint at = CGPointZero;
                CTRunGetPositions((__bridge CTRunRef)run, CFRangeMake(0, 1), &at);
                CGContextSetFillColorWithColor(c, [(id)background CGColor]);
                CGContextFillRect(c, CGRectMake(p.x + at.x, p.y - up * (line->height - line->ascent),
                    CTRunGetTypographicBounds((__bridge CTRunRef)run, CFRangeMake(0, 0), NULL, NULL, NULL), up * line->height));
            }
        }
        CGContextSetTextPosition(c, p.x, p.y);
        for (id run in (__bridge NSArray *)CTLineGetGlyphRuns(line->line)) {
            CTRunDraw((__bridge CTRunRef)run, c, CFRangeMake(0, 0));
        }
        Decorate(c, line, p, up);
    }
    CGContextRestoreGState(c);
    [context _setActualScaleFactor:1 totalBounds:CGRectMake(0, 0, l.maxX - l.minX, l.height)];
    UIFLayoutFree(&l);
}

/* an empty string is measured with its attributes: a space that UIFTypesetter does not count */
static NSAttributedString *Attributed(NSString *s, NSDictionary *a) {
    if (!s.length) {
        NSMutableDictionary *m = a ? [a mutableCopy] : [NSMutableDictionary dictionary];
        m[@"UIFEmpty"] = @YES;
        return [[NSAttributedString alloc] initWithString:@" " attributes:m];
    }
    return [[NSAttributedString alloc] initWithString:s attributes:a];
}
#define BLOCK (NSStringDrawingUsesLineFragmentOrigin)

@implementation NSString (NSStringDrawing)
- (CGSize)sizeWithAttributes:(NSDictionary *)attrs { return Measure(Attributed(self, attrs), CGSizeZero, BLOCK, nil).size; }
- (void)drawAtPoint:(CGPoint)point withAttributes:(NSDictionary *)attrs { Draw(Attributed(self, attrs), (CGRect){ point, CGSizeZero }, AtPoint, BLOCK, nil); }
- (void)drawInRect:(CGRect)rect withAttributes:(NSDictionary *)attrs { Draw(Attributed(self, attrs), rect, InRect, BLOCK, nil); }
- (CGRect)boundingRectWithSize:(CGSize)size options:(NSStringDrawingOptions)options attributes:(NSDictionary *)attrs context:(NSStringDrawingContext *)context { return Measure(Attributed(self, attrs), size, options, context); }
- (CGRect)boundingRectWithSize:(CGSize)size options:(NSStringDrawingOptions)options attributes:(NSDictionary *)attrs { return Measure(Attributed(self, attrs), size, options, nil); }
- (void)drawWithRect:(CGRect)rect options:(NSStringDrawingOptions)options attributes:(NSDictionary *)attrs context:(NSStringDrawingContext *)context { Draw(Attributed(self, attrs), rect, InRect, options, context); }
- (void)drawWithRect:(CGRect)rect options:(NSStringDrawingOptions)options attributes:(NSDictionary *)attrs { Draw(Attributed(self, attrs), rect, InRect, options, nil); }
@end

@implementation NSAttributedString (NSStringDrawing)
- (CGSize)size { return Measure(self, CGSizeZero, BLOCK, nil).size; }
- (void)drawAtPoint:(CGPoint)point { Draw(self, (CGRect){ point, CGSizeZero }, AtPoint, BLOCK, nil); }
- (void)drawInRect:(CGRect)rect { Draw(self, rect, InRect, BLOCK, nil); }
- (CGRect)boundingRectWithSize:(CGSize)size options:(NSStringDrawingOptions)options context:(NSStringDrawingContext *)context { return Measure(self, size, options, context); }
- (CGRect)boundingRectWithSize:(CGSize)size options:(NSStringDrawingOptions)options { return Measure(self, size, options, nil); }
- (void)drawWithRect:(CGRect)rect options:(NSStringDrawingOptions)options context:(NSStringDrawingContext *)context { Draw(self, rect, InRect, options, context); }
- (void)drawWithRect:(CGRect)rect options:(NSStringDrawingOptions)options { Draw(self, rect, InRect, options, nil); }
@end
