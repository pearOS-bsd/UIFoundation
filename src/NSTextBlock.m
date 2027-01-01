/* NSTextBlock.m -- our NSTextBlock (UIFoundation), BSD-2-Clause.  What it does is what test/reflect_probe.m sees in Apple's class on macOS 26:
 * one table of numbers: the dimensions in slots 0 ... 6, the padding in 8 ... 11, the border in 12 ... 15, the margin in 16 ... 19 (the edge is added to the base); a bit mask of value types
 * (bit n for slot n, percentage when set); the vertical alignment in the two top bits of the same mask (anything above 3 is cut); archived as NSParam<n> (only what is not zero) and NSValueTypes. */
#import <CoreGraphics/CoreGraphics.h>
#import "NSTextBlock.h"

@interface NSObject (UIFBlockContext)
+ (id)currentContext;
- (void *)CGContext;
- (id)table;
- (BOOL)collapsesBorders;
- (void *)CGColor;
@end

@implementation NSTextBlock {
    double _p[20];
    uint32_t _types;          /* bits 0 ... 19: value types; bits 30, 31: vertical alignment */
    id _background;
    id _borderColors[4];
}

+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)_initBlock { return [super init]; }   /* the designated initializer: subclasses whose -init raises copy through it */
- (instancetype)init { return [self _initBlock]; }

static int Slot(NSInteger layer, NSInteger edge) { return (layer == NSTextBlockPadding ? 8 : layer == NSTextBlockBorder ? 12 : 16) + (int)(edge & 3); }

- (void)_set:(double)v type:(NSTextBlockValueType)t slot:(int)s
{
    if (s < 0 || s > 19) return;
    _p[s] = v; if (t) _types |= 1u << s; else _types &= ~(1u << s);
}

- (void)setValue:(CGFloat)v type:(NSTextBlockValueType)t forDimension:(NSTextBlockDimension)d { [self _set:v type:t slot:(int)d]; }
- (CGFloat)valueForDimension:(NSTextBlockDimension)d { return d >= 0 && d < 8 ? _p[d] : 0; }
- (NSTextBlockValueType)valueTypeForDimension:(NSTextBlockDimension)d { return d >= 0 && d < 8 ? (_types >> d) & 1 : 0; }
- (void)setContentWidth:(CGFloat)v type:(NSTextBlockValueType)t { [self setValue:v type:t forDimension:NSTextBlockWidth]; }
- (CGFloat)contentWidth { return _p[0]; }
- (NSTextBlockValueType)contentWidthValueType { return _types & 1; }
- (void)setWidth:(CGFloat)v type:(NSTextBlockValueType)t forLayer:(NSTextBlockLayer)l edge:(NSInteger)e { [self _set:v type:t slot:Slot(l, e)]; }
- (void)setWidth:(CGFloat)v type:(NSTextBlockValueType)t forLayer:(NSTextBlockLayer)l { for (int e = 0; e < 4; e++) [self setWidth:v type:t forLayer:l edge:e]; }
- (CGFloat)widthForLayer:(NSTextBlockLayer)l edge:(NSInteger)e { return _p[Slot(l, e)]; }
- (NSTextBlockValueType)widthValueTypeForLayer:(NSTextBlockLayer)l edge:(NSInteger)e { return (_types >> Slot(l, e)) & 1; }
- (NSTextBlockVerticalAlignment)verticalAlignment { return (_types >> 30) & 3; }
- (void)setVerticalAlignment:(NSTextBlockVerticalAlignment)a { _types = (_types & 0x3FFFFFFFu) | (((uint32_t)a & 3) << 30); }
- (id)backgroundColor { return _background; }
- (void)setBackgroundColor:(id)c { _background = [c copy]; }
- (void)setBorderColor:(id)c { for (int e = 0; e < 4; e++) _borderColors[e] = c; }
- (void)setBorderColor:(id)c forEdge:(NSInteger)e { _borderColors[e & 3] = c; }
- (id)borderColorForEdge:(NSInteger)e { return _borderColors[e & 3]; }

/* the background inside the margin, then the border round it; a table's background covers its margin too (test/table_probe.m) */
- (void)drawBackgroundWithFrame:(CGRect)frame inView:(id)view characterRange:(NSRange)range layoutManager:(id)manager
{
    id g = [NSClassFromString(@"NSGraphicsContext") currentContext];
    CGContextRef c = (CGContextRef)[g CGContext];
    if (!c) return;
    CGFloat m[4], w[4];
    for (int e = 0; e < 4; e++) { m[e] = _p[Slot(NSTextBlockMargin, e)]; w[e] = _p[Slot(NSTextBlockBorder, e)]; }
    if ([self respondsToSelector:@selector(table)] ? [(id)[(id)self table] collapsesBorders] : [self respondsToSelector:@selector(collapsesBorders)] && [(id)self collapsesBorders])
        for (int e = 0; e < 4; e++) w[e] = ceil(w[e]) / 2;
    CGRect box = CGRectMake(frame.origin.x + m[0], frame.origin.y + m[1], frame.size.width - m[0] - m[2], frame.size.height - m[1] - m[3]);
    CGContextSaveGState(c);
    if (_background) {
        CGContextSetFillColorWithColor(c, (CGColorRef)[_background CGColor]);
        CGContextFillRect(c, CGRectIntegral([self respondsToSelector:@selector(numberOfColumns)] ? frame : box));
    }
    CGRect edges[4] = {
        CGRectMake(box.origin.x, box.origin.y, w[0], box.size.height), CGRectMake(box.origin.x, box.origin.y, box.size.width, w[1]),
        CGRectMake(CGRectGetMaxX(box) - w[2], box.origin.y, w[2], box.size.height), CGRectMake(box.origin.x, CGRectGetMaxY(box) - w[3], box.size.width, w[3]) };
    for (int e = 0; e < 4; e++)
        if (w[e] > 0 && _borderColors[e]) {
            CGContextSetFillColorWithColor(c, (CGColorRef)[_borderColors[e] CGColor]);
            CGContextFillRect(c, CGRectIntegral(edges[e]));
        }
    CGContextRestoreGState(c);
}

- (id)copyWithZone:(NSZone *)zone
{
    NSTextBlock *c = [[[self class] allocWithZone:zone] _initBlock];
    memcpy(c->_p, _p, sizeof _p); c->_types = _types; c->_background = _background; for (int e = 0; e < 4; e++) c->_borderColors[e] = _borderColors[e];
    return c;
}

- (void)encodeWithCoder:(NSCoder *)c
{
    for (int i = 0; i < 20; i++) if (_p[i] != 0) [c encodeDouble:_p[i] forKey:[NSString stringWithFormat:@"NSParam%d", i]];
    if (_types) [c encodeInt64:_types forKey:@"NSValueTypes"];
    if (_background) [c encodeObject:_background forKey:@"NSBackgroundColor"];
}

- (instancetype)initWithCoder:(NSCoder *)c
{
    self = [self _initBlock];
    if (!self) return nil;
    for (int i = 0; i < 20; i++) _p[i] = [c decodeDoubleForKey:[NSString stringWithFormat:@"NSParam%d", i]];
    _types = (uint32_t)[c decodeInt64ForKey:@"NSValueTypes"];
    _background = [c decodeObjectForKey:@"NSBackgroundColor"];
    return self;
}
@end
