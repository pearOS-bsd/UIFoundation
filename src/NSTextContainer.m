/*
 * NSTextContainer.m — 1:1 (core). See NSTextContainer.h for interface evidence.
 *
 * -initWithSize: records the size and the classic default lineFragmentPadding of
 * 5.0; tracking flags and lineBreakMode map to _tcFlags (widthTracksTextView b0,
 * heightTracksTextView b1, lineBreakMode b3-6). The layout manager link and the
 * line-fragment geometry are stage2.
 */
#import <CoreText/CoreText.h>
#import "NSTextContainer.h"

/* CoreText's own, which UIFoundation calls for exclusion paths */
extern CFArrayRef CTFramesetterCreateCGRectArray(CGPathRef path, CFDictionaryRef frame, CFArrayRef clips, CGFloat minY, CGFloat maxY);
extern bool CTFramesetterFindRectPosition(CGPathRef path, CFDictionaryRef frame, CFArrayRef clips, int count, CGFloat *position, CGFloat minY, CGFloat maxY);

@interface NSObject (UIFPath)
- (CGPathRef)CGPath;
- (NSInteger)windingRule;
@end

@interface NSObject (UIFLayout)
- (void)textContainerChangedGeometry:(NSTextContainer *)container;
@end

@implementation NSTextContainer {
    CGSize _size;
    CGFloat _lineFragmentPadding;
    NSUInteger _maximumLines;
    NSLineBreakMode _lineBreakMode;
    BOOL _widthTracksTextView;      /* _tcFlags b0 */
    BOOL _heightTracksTextView;     /* _tcFlags b1 */
    NSArray *_exclusionPaths;
}

- (instancetype)initWithSize:(CGSize)size
{
    self = [super init];
    if (self) {
        _size = size;
        _lineFragmentPadding = 5.0;   /* classic AppKit default */
        _maximumLines = 0;
        _lineBreakMode = NSLineBreakByWordWrapping;
        _exclusionPaths = @[];
    }
    return self;
}

- (instancetype)init { return [self initWithSize:CGSizeZero]; }

- (void)changed { [(id)self.layoutManager textContainerChangedGeometry:self]; [(id)self.textLayoutManager textContainerChangedGeometry:self]; }
- (CGSize)size { return _size; }
- (void)setSize:(CGSize)v { _size = v; [self changed]; }
- (CGFloat)lineFragmentPadding { return _lineFragmentPadding; }
- (void)setLineFragmentPadding:(CGFloat)v { _lineFragmentPadding = v; [self changed]; }
- (NSUInteger)maximumNumberOfLines { return _maximumLines; }
- (void)setMaximumNumberOfLines:(NSUInteger)v { _maximumLines = v; [self changed]; }
- (NSLineBreakMode)lineBreakMode { return _lineBreakMode; }
- (void)setLineBreakMode:(NSLineBreakMode)v { _lineBreakMode = v; [self changed]; }
- (BOOL)widthTracksTextView { return _widthTracksTextView; }
- (void)setWidthTracksTextView:(BOOL)v { _widthTracksTextView = v; }
- (BOOL)heightTracksTextView { return _heightTracksTextView; }
- (void)setHeightTracksTextView:(BOOL)v { _heightTracksTextView = v; }
- (NSArray *)exclusionPaths { return _exclusionPaths; }
- (BOOL)isSimpleRectangularTextContainer { return !_exclusionPaths.count; }
- (void)setExclusionPaths:(NSArray *)v { _exclusionPaths = [v copy] ?: @[]; [self changed]; }

/* As -[NSTextContainer lineFragmentRectForProposedRect:atIndex:writingDirection:remainingRect:]: CoreText cuts the band of the line by the
 * paths; parts of 14 points or less are not used; a band with no part moves down.  What remains reaches from the next part to the far side. */
- (CGRect)lineFragmentRectForProposedRect:(CGRect)proposed atIndex:(NSUInteger)index writingDirection:(NSInteger)direction remainingRect:(CGRect *)remaining
{
    if (remaining) *remaining = CGRectZero;
    CGFloat width = _size.width > 0 && _size.width < 1e7 ? _size.width : 1e7, height = _size.height > 0 && _size.height < 1e7 ? _size.height : 1e7;
    CGFloat y = MAX(proposed.origin.y, 0), h = proposed.size.height;
    CGFloat x = MAX(proposed.origin.x, 0), right = MIN(CGRectGetMaxX(proposed), width);
    if (right <= x || y + h > height) return CGRectZero;
    if (!_exclusionPaths.count) return CGRectMake(x, y, right - x, h);
    NSMutableArray *clips = [NSMutableArray array];
    for (id path in _exclusionPaths) {
        BOOL evenOdd = [path respondsToSelector:@selector(windingRule)] && [path windingRule] == 1;
        [clips addObject:@{ (__bridge id)kCTFramePathClippingPathAttributeName: (__bridge id)[path CGPath],
                            (__bridge id)kCTFramePathFillRuleAttributeName: @(evenOdd ? kCTFramePathFillEvenOdd : kCTFramePathFillWindingNumber) }];
    }
    CGPathRef box = CGPathCreateWithRect(CGRectMake(0, 0, width, height), NULL);
    CGRect answer = CGRectZero;
    while (y + h <= height) {
        NSArray *parts = CFBridgingRelease(CTFramesetterCreateCGRectArray(box, NULL, (__bridge CFArrayRef)clips, y, y + h));
        BOOL rtl = direction == 1;
        NSUInteger n = parts.count;
        for (NSUInteger i = 0; i < n && CGRectIsEmpty(answer); i++) {
            CGRect r;
            CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)parts[rtl ? n - 1 - i : i], &r);
            CGFloat a = MAX(r.origin.x, x), b = MIN(CGRectGetMaxX(r), right);
            if (b - a <= 14) continue;
            answer = CGRectMake(a, y, b - a, h);
            CGRect next;
            if (remaining && i + 1 < n) {
                CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)parts[rtl ? n - 2 - i : i + 1], &next);
                CGFloat from = rtl ? x : next.origin.x, to = rtl ? CGRectGetMaxX(next) : right;
                if (to > from) *remaining = CGRectMake(from, y, to - from, h);
            }
        }
        if (!CGRectIsEmpty(answer)) break;
        CGFloat below = y;
        /* no position is found for a band wholly inside a path, or when only narrow parts remain: then the next whole point or path end */
        if (!CTFramesetterFindRectPosition(box, NULL, (__bridge CFArrayRef)clips, 1, &below, y, y + h) || below <= y) {
            below = floor(y) + 1;
            for (id path in _exclusionPaths) {
                CGFloat bottom = CGRectGetMaxY(CGPathGetPathBoundingBox([path CGPath]));
                if (bottom > y) below = MIN(below, bottom);
            }
        }
        y = below;
    }
    CGPathRelease(box);
    return answer;
}

@end
