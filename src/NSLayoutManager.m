/* NSLayoutManager.m -- TextKit 1 over UIFTypesetter.  BSD-2-Clause, compiled with ARC.
 * The whole text is laid out again after a change (contiguous layout); glyph indexes are CoreText's glyphs in character order, each
 * paragraph separator one glyph.  Geometry as observed with test/layout_probe.m on Apple's. */
#import "NSLayoutManager.h"
#import "NSParagraphStyle.h"
#import "UIFTypesetter.h"
#import "NSTextAttachment.h"

@protocol UIFLayoutContext
+ (id)currentContext;
- (CGContextRef)CGContext;
- (BOOL)isFlipped;
@end

typedef struct { NSUInteger character; CGFloat x, advance; CGGlyph glyph; } Glyph;
typedef struct {
    NSUInteger first, count;            /* glyphs */
    NSUInteger container;
    CGRect rect, used;
    CGFloat baseline;                   /* from rect.origin.y */
    CTLineRef line;
    CGFloat x;                          /* of the CTLine in the container */
} Fragment;

@implementation NSLayoutManager {
    NSMutableArray<NSTextContainer *> *_containers;
    Glyph *_glyphs;
    Fragment *_lines;
    NSUInteger _glyphCount, _glyphRoom, _lineCount, _lineRoom;
    CGRect _extra, _extraUsed;
    NSTextContainer *_extraContainer;
    BOOL _valid;
}

- (instancetype)init {
    if ((self = [super init])) { _containers = [NSMutableArray array]; _usesFontLeading = YES; _typesetterBehavior = -1; }
    return self;
}

- (void)forget {
    for (NSUInteger i = 0; i < _lineCount; i++) CFRelease(_lines[i].line);
    _lineCount = _glyphCount = 0;
    _extra = _extraUsed = CGRectZero;
    _extraContainer = nil;
    _valid = NO;
}
- (void)dealloc {
    for (NSTextContainer *c in _containers) if (c.layoutManager == self) c.layoutManager = nil;
    [self forget];
    free(_glyphs);
    free(_lines);
}

- (NSArray *)textContainers { return [_containers copy]; }
- (void)insertTextContainer:(NSTextContainer *)container atIndex:(NSUInteger)index {
    [_containers insertObject:container atIndex:index];
    container.layoutManager = self;
    [self forget];
}
- (void)addTextContainer:(NSTextContainer *)container { [self insertTextContainer:container atIndex:_containers.count]; }
- (void)removeTextContainerAtIndex:(NSUInteger)index {
    _containers[index].layoutManager = nil;
    [_containers removeObjectAtIndex:index];
    [self forget];
}
- (void)textContainerChangedGeometry:(NSTextContainer *)container { [self forget]; }
- (void)setTextStorage:(NSTextStorage *)storage { _textStorage = storage; [self forget]; }
- (void)replaceTextStorage:(NSTextStorage *)storage {
    NSTextStorage *old = _textStorage;
    [old removeLayoutManager:self];
    [storage addLayoutManager:self];
}
- (void)setUsesFontLeading:(BOOL)v { _usesFontLeading = v; [self forget]; }
- (void)processEditingForTextStorage:(NSTextStorage *)storage edited:(NSUInteger)mask range:(NSRange)range changeInLength:(NSInteger)delta invalidatedRange:(NSRange)invalidated { [self forget]; }

- (void)addGlyph:(Glyph)g {
    if (_glyphCount == _glyphRoom) _glyphs = realloc(_glyphs, (_glyphRoom = _glyphRoom ? _glyphRoom * 2 : 64) * sizeof *_glyphs);
    _glyphs[_glyphCount++] = g;
}

static int ByCharacter(const void *a, const void *b) {
    NSUInteger x = ((const Glyph *)a)->character, y = ((const Glyph *)b)->character;
    return x < y ? -1 : x > y;
}

/* the glyphs of a line, then one for each character of the paragraph separator */
- (void)glyphsOfLine:(CTLineRef)line range:(NSRange)range offset:(NSUInteger)offset {
    NSUInteger first = _glyphCount, covered = range.location;
    CGFloat end = 0;
    for (id run in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
        CTRunRef r = (__bridge CTRunRef)run;
        CFIndex n = CTRunGetGlyphCount(r);
        for (CFIndex i = 0; i < n; i++) {
            CGPoint p; CGSize a; CGGlyph g; CFIndex c;
            CTRunGetPositions(r, CFRangeMake(i, 1), &p);
            CTRunGetAdvances(r, CFRangeMake(i, 1), &a);
            CTRunGetGlyphs(r, CFRangeMake(i, 1), &g);
            CTRunGetStringIndices(r, CFRangeMake(i, 1), &c);
            c += offset;
            [self addGlyph:(Glyph){ c, p.x, a.width, g }];
            covered = MAX(covered, (NSUInteger)c + 1);
            end = MAX(end, p.x + a.width);
        }
    }
    qsort(_glyphs + first, _glyphCount - first, sizeof *_glyphs, ByCharacter);
    NSString *s = _textStorage.string;
    for (NSUInteger c = covered; c < NSMaxRange(range); c++) {
        unichar u = [s characterAtIndex:c];
        if (u == '\n' || u == '\r' || u == 0x2029 || u == 0x2028) [self addGlyph:(Glyph){ c, end, 0, 0 }];
    }
}

- (void)layout {
    if (_valid) return;
    [self forget];
    _valid = YES;
    if (!_containers.count) return;
    NSTextStorage *text = _textStorage;
    NSUInteger length = text.length, at = 0;
    BOOL wantExtra = !length || [[NSCharacterSet characterSetWithCharactersInString:@"\n\r\u2028\u2029"] characterIsMember:[text.string characterAtIndex:length - 1]];
    for (NSUInteger c = 0; c < _containers.count && (at < length || (c == 0 && !length) || wantExtra); c++) {
        NSTextContainer *tc = _containers[c];
        CGFloat pad = tc.lineFragmentPadding, width = tc.size.width, height = tc.size.height, y = 0;
        NSAttributedString *rest = at ? [text attributedSubstringFromRange:NSMakeRange(at, length - at)] : text;
        UIFLayout l = UIFLayoutString(rest, width > 0 && width < CGFLOAT_MAX / 2 ? MAX(width - 2 * pad, 1) : 0, 0,
            NSStringDrawingUsesLineFragmentOrigin | UIFLayoutManagerLines | (_usesFontLeading ? NSStringDrawingUsesFontLeading : 0), 0);
        NSUInteger taken = 0, start = at;
        for (NSUInteger i = 0; i < l.count; i++) {
            UIFLine *u = &l.lines[i];
            BOOL last = i + 1 == l.count;
            CGFloat h = u->height, rectHeight = h + (last ? 0 : u->lineSpacing + u->after), before = u->before;
            if (height > 0 && y + before + h > height + 0.001) break;
            if (tc.maximumNumberOfLines && taken >= tc.maximumNumberOfLines) break;
            CGFloat full = CTLineGetTypographicBounds(u->line, NULL, NULL, NULL);
            if (u->range.length == 0) full = 0;
            CGFloat x = pad + u->x, w = MIN(full, u->width);
            CGRect frame = CGRectMake(0, y, width, before + rectHeight);
            CGRect used = CGRectMake(x - pad, y + before, w + 2 * pad, h + (last ? 0 : u->lineSpacing));
            if (u->range.length == 0) {         /* the empty line after a final separator, or of an empty text */
                _extra = frame; _extraUsed = used; _extraContainer = tc; wantExtra = NO;
                break;
            }
            if (_lineCount == _lineRoom) _lines = realloc(_lines, (_lineRoom = _lineRoom ? _lineRoom * 2 : 16) * sizeof *_lines);
            NSUInteger first = _glyphCount;
            [self glyphsOfLine:u->line range:NSMakeRange(start + u->range.location, u->range.length) offset:start];
            _lines[_lineCount++] = (Fragment){ first, _glyphCount - first, c, frame, used, before + u->ascent, (CTLineRef)CFRetain(u->line), x };
            y += before + rectHeight;
            at = start + NSMaxRange(u->range);
            taken++;
        }
        UIFLayoutFree(&l);
        if (!length) break;
    }
    if (at < length) {          /* what no container has room for has its glyphs too */
        CTLineRef rest = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)[text attributedSubstringFromRange:NSMakeRange(at, length - at)]);
        [self glyphsOfLine:rest range:NSMakeRange(at, length - at) offset:at];
        CFRelease(rest);
    }
}

- (NSUInteger)numberOfGlyphs { [self layout]; return _glyphCount; }
- (CGGlyph)CGGlyphAtIndex:(NSUInteger)g { [self layout]; return g < _glyphCount ? _glyphs[g].glyph : 0; }
- (NSInteger)propertyForGlyphAtIndex:(NSUInteger)g {
    [self layout];
    if (g >= _glyphCount) return 0;
    unichar u = [_textStorage.string characterAtIndex:_glyphs[g].character];
    return u == '\t' || u == '\n' || u == '\r' || u == 0x2028 || u == 0x2029 ? 2 /* control */ : u == ' ' ? 4 /* elastic */ : 0;
}
- (NSUInteger)characterIndexForGlyphAtIndex:(NSUInteger)g { [self layout]; return g < _glyphCount ? _glyphs[g].character : _textStorage.length; }
/* the first glyph at or after a character */
static NSUInteger GlyphFrom(const Glyph *glyphs, NSUInteger count, NSUInteger character) {
    NSUInteger low = 0, high = count;
    while (low < high) { NSUInteger mid = (low + high) / 2; if (glyphs[mid].character < character) low = mid + 1; else high = mid; }
    return low;
}
- (NSUInteger)glyphIndexForCharacterAtIndex:(NSUInteger)c {
    [self layout];
    NSUInteger g = GlyphFrom(_glyphs, _glyphCount, c);
    return g < _glyphCount && _glyphs[g].character > c && g ? g - 1 : g;       /* inside a ligature or a surrogate pair */
}
- (NSRange)glyphRangeForCharacterRange:(NSRange)range actualCharacterRange:(NSRangePointer)actual {
    [self layout];
    NSUInteger a = [self glyphIndexForCharacterAtIndex:range.location];
    NSUInteger b = range.length ? GlyphFrom(_glyphs, _glyphCount, NSMaxRange(range)) : a;
    NSRange g = NSMakeRange(a, b - a);
    if (actual) *actual = [self characterRangeForGlyphRange:g actualGlyphRange:NULL];
    return g;
}
- (NSRange)characterRangeForGlyphRange:(NSRange)range actualGlyphRange:(NSRangePointer)actual {
    [self layout];
    NSUInteger a = [self characterIndexForGlyphAtIndex:range.location];
    NSUInteger b = range.length ? [self characterIndexForGlyphAtIndex:NSMaxRange(range)] : a;
    if (actual) *actual = range;
    return NSMakeRange(a, b - a);
}
- (void)ensureGlyphsForCharacterRange:(NSRange)r { [self layout]; }
- (void)ensureGlyphsForGlyphRange:(NSRange)r { [self layout]; }
- (void)ensureLayoutForCharacterRange:(NSRange)r { [self layout]; }
- (void)ensureLayoutForGlyphRange:(NSRange)r { [self layout]; }
- (void)ensureLayoutForTextContainer:(NSTextContainer *)c { [self layout]; }
- (void)ensureLayoutForBoundingRect:(CGRect)b inTextContainer:(NSTextContainer *)c { [self layout]; }
- (void)invalidateLayoutForCharacterRange:(NSRange)r actualCharacterRange:(NSRangePointer)actual { [self forget]; if (actual) *actual = r; }
- (void)invalidateGlyphsForCharacterRange:(NSRange)r changeInLength:(NSInteger)d actualCharacterRange:(NSRangePointer)actual { [self forget]; if (actual) *actual = r; }
- (void)invalidateDisplayForCharacterRange:(NSRange)r {}
- (void)invalidateDisplayForGlyphRange:(NSRange)r {}

- (const Fragment *)fragmentOfGlyph:(NSUInteger)g {
    [self layout];
    for (NSUInteger i = 0; i < _lineCount; i++)
        if (g >= _lines[i].first && g < _lines[i].first + _lines[i].count) return &_lines[i];
    return NULL;
}
- (NSTextContainer *)textContainerForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)range {
    const Fragment *f = [self fragmentOfGlyph:g];
    if (!f) return nil;
    NSTextContainer *c = _containers[f->container];
    if (range) *range = [self glyphRangeForTextContainer:c];
    return c;
}
- (NSRange)glyphRangeForTextContainer:(NSTextContainer *)container {
    [self layout];
    NSUInteger c = [_containers indexOfObjectIdenticalTo:container], first = 0, count = 0;
    for (NSUInteger i = 0; i < _lineCount; i++)
        if (_lines[i].container == c) { if (!count) first = _lines[i].first; count += _lines[i].count; }
    return NSMakeRange(first, count);
}
- (CGRect)usedRectForTextContainer:(NSTextContainer *)container {
    [self layout];
    NSUInteger c = [_containers indexOfObjectIdenticalTo:container];
    CGRect all = CGRectZero;
    BOOL any = NO;
    for (NSUInteger i = 0; i < _lineCount; i++)
        if (_lines[i].container == c) { all = any ? CGRectUnion(all, _lines[i].used) : _lines[i].used; any = YES; }
    if (_extraContainer == container) all = any ? CGRectUnion(all, _extraUsed) : _extraUsed;
    return all;
}
- (CGRect)lineFragmentRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)range {
    const Fragment *f = [self fragmentOfGlyph:g];
    if (range) *range = f ? NSMakeRange(f->first, f->count) : NSMakeRange(0, 0);
    return f ? f->rect : CGRectZero;
}
- (CGRect)lineFragmentUsedRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)range {
    const Fragment *f = [self fragmentOfGlyph:g];
    if (range) *range = f ? NSMakeRange(f->first, f->count) : NSMakeRange(0, 0);
    return f ? f->used : CGRectZero;
}
- (CGPoint)locationForGlyphAtIndex:(NSUInteger)g {
    const Fragment *f = [self fragmentOfGlyph:g];
    if (!f) return CGPointZero;
    CGFloat x = f->x + _glyphs[g].x, width = _containers[f->container].size.width;
    NSTextAttachment *attachment = [_textStorage.string characterAtIndex:_glyphs[g].character] == 0xFFFC
        ? [_textStorage attribute:@"NSAttachment" atIndex:_glyphs[g].character effectiveRange:NULL] : nil;
    /* an attachment's glyph is where its own bounds put it */
    CGFloat lift = attachment.contents || attachment.image || attachment.fileWrapper ? attachment.bounds.origin.y : 0;
    return CGPointMake(width > 0 ? MIN(x, width) : x, f->baseline - lift);
}
- (CGRect)extraLineFragmentRect { [self layout]; return _extra; }
- (CGRect)extraLineFragmentUsedRect { [self layout]; return _extraUsed; }
- (NSTextContainer *)extraLineFragmentTextContainer { [self layout]; return _extraContainer; }

- (void)enumerateLineFragmentsForGlyphRange:(NSRange)range usingBlock:(void (^)(CGRect, CGRect, NSTextContainer *, NSRange, BOOL *))block {
    [self layout];
    BOOL stop = NO;
    for (NSUInteger i = 0; i < _lineCount && !stop; i++) {
        const Fragment *f = &_lines[i];
        if (f->first + f->count > range.location && f->first < NSMaxRange(range))
            block(f->rect, f->used, _containers[f->container], NSMakeRange(f->first, f->count), &stop);
    }
}

- (CGRect)boundingRectForGlyphRange:(NSRange)range inTextContainer:(NSTextContainer *)container {
    [self layout];
    NSUInteger c = [_containers indexOfObjectIdenticalTo:container];
    CGFloat pad = container.lineFragmentPadding, width = container.size.width;
    CGRect all = CGRectNull;
    for (NSUInteger i = 0; i < _lineCount; i++) {
        const Fragment *f = &_lines[i];
        NSUInteger a = MAX(range.location, f->first), b = MIN(NSMaxRange(range), f->first + f->count);
        if (f->container != c || a >= b) continue;
        CGFloat x0 = f->x + _glyphs[a].x, x1 = f->x + _glyphs[b - 1].x + _glyphs[b - 1].advance;
        /* a range that goes on to the next line, or comes from the one before, reaches the edge */
        if (NSMaxRange(range) > f->first + f->count) x1 = width - pad;
        if (range.location < f->first) x0 = pad;
        all = CGRectUnion(all, CGRectMake(x0, f->rect.origin.y, x1 - x0, f->rect.size.height));
    }
    return CGRectIsNull(all) ? CGRectZero : all;
}

- (NSRange)glyphRangeForBoundingRect:(CGRect)bounds inTextContainer:(NSTextContainer *)container {
    [self layout];
    NSUInteger c = [_containers indexOfObjectIdenticalTo:container], first = 0, end = 0;
    for (NSUInteger i = 0; i < _lineCount; i++) {
        const Fragment *f = &_lines[i];
        if (f->container != c || !CGRectIntersectsRect(f->rect, bounds)) continue;
        if (!end) first = f->first;
        end = f->first + f->count;
    }
    return end ? NSMakeRange(first, end - first) : NSMakeRange(0, 0);
}
- (NSRange)glyphRangeForBoundingRectWithoutAdditionalLayout:(CGRect)bounds inTextContainer:(NSTextContainer *)container { return [self glyphRangeForBoundingRect:bounds inTextContainer:container]; }

- (NSUInteger)glyphIndexForPoint:(CGPoint)point inTextContainer:(NSTextContainer *)container fractionOfDistanceThroughGlyph:(CGFloat *)fraction {
    [self layout];
    NSUInteger c = [_containers indexOfObjectIdenticalTo:container];
    const Fragment *f = NULL;
    BOOL below = NO;
    for (NSUInteger i = 0; i < _lineCount; i++) {
        if (_lines[i].container != c) continue;
        f = &_lines[i];
        below = point.y >= CGRectGetMaxY(f->rect);
        if (!below) break;
    }
    CGFloat part = 0;
    NSUInteger g = 0;
    if (f && f->count) {
        g = f->first;
        for (NSUInteger i = f->first; i < f->first + f->count && f->x + _glyphs[i].x <= point.x; i++) g = i;
        CGFloat x = f->x + _glyphs[g].x, a = _glyphs[g].advance;
        part = below ? 1 : a > 0 ? MIN(MAX((point.x - x) / a, 0), 1) : point.x > x ? 1 : 0;
        if (below) g = f->first + f->count - 1;
    }
    if (fraction) *fraction = part;
    return g;
}
- (NSUInteger)glyphIndexForPoint:(CGPoint)point inTextContainer:(NSTextContainer *)container { return [self glyphIndexForPoint:point inTextContainer:container fractionOfDistanceThroughGlyph:NULL]; }
- (CGFloat)fractionOfDistanceThroughGlyphForPoint:(CGPoint)point inTextContainer:(NSTextContainer *)container {
    CGFloat part = 0;
    [self glyphIndexForPoint:point inTextContainer:container fractionOfDistanceThroughGlyph:&part];
    return part;
}
- (NSUInteger)characterIndexForPoint:(CGPoint)point inTextContainer:(NSTextContainer *)container fractionOfDistanceBetweenInsertionPoints:(CGFloat *)fraction {
    NSUInteger g = [self glyphIndexForPoint:point inTextContainer:container fractionOfDistanceThroughGlyph:fraction];
    return _glyphCount ? _glyphs[g].character : 0;
}

- (void)drawBackgroundForGlyphRange:(NSRange)range atPoint:(CGPoint)origin { [self draw:range at:origin background:YES]; }
- (void)drawGlyphsForGlyphRange:(NSRange)range atPoint:(CGPoint)origin { [self draw:range at:origin background:NO]; }
- (void)draw:(NSRange)range at:(CGPoint)origin background:(BOOL)background {
    [self layout];
    id<UIFLayoutContext> g = [(Class<UIFLayoutContext>)NSClassFromString(@"NSGraphicsContext") currentContext];
    CGContextRef c = [g CGContext];
    if (!c) return;
    BOOL flipped = [g isFlipped];
    for (NSUInteger i = 0; i < _lineCount; i++) {
        const Fragment *f = &_lines[i];
        if (f->first + f->count <= range.location || f->first >= NSMaxRange(range)) continue;
        UIFDrawLine(c, f->line, CGPointMake(origin.x + f->x, origin.y + f->rect.origin.y + f->baseline), flipped, background,
            f->rect.size.height - f->baseline, f->rect.size.height);
    }
}

- (CGFloat)defaultLineHeightForFont:(id)font {
    CGFloat a, d, l;
    UIFFontLineMetrics((__bridge CTFontRef)font, _usesFontLeading, &a, &d, &l);
    return a + d + floor(l + 0.5);
}
- (CGFloat)defaultBaselineOffsetForFont:(id)font {
    CGFloat a, d, l;
    UIFFontLineMetrics((__bridge CTFontRef)font, _usesFontLeading, &a, &d, &l);
    return a;
}
@end
