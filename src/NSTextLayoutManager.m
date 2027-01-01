/* NSTextLayoutManager (TextKit 2): a layout fragment for each paragraph, line fragments over UIFTypesetter, segments and the viewport.
 * BSD-2-Clause, compiled with ARC.  Geometry as observed with test/textkit2_probe.m on macOS 26.7.2; rendering surface and point lookup as decompiled from
 * -[NSTextLayoutFragment renderingSurfaceBounds], -[NSTextLineFragment imageBounds] and -[NSTextLineFragment characterIndexForPoint:fractionOfDistanceThroughGlyph:].
 * The whole text is laid out after a change. */
#import "NSTextKit2.h"
#import "NSParagraphStyle.h"
#import "UIFTypesetter.h"

@implementation NSTextLineFragment {
@public
    CTLineRef _line;
    CGRect _bounds;
    CGPoint _origin;
    BOOL _simple;               /* the one line of a paragraph: a point past its glyphs is not a character */
    NSUInteger _contentsEnd;    /* in the attributed string: where the paragraph separator of this line begins */
}
- (instancetype)initWithAttributedString:(NSAttributedString *)string range:(NSRange)range {
    if ((self = [super init])) { _attributedString = string; _characterRange = range; _contentsEnd = NSMaxRange(range); }
    return self;
}
- (instancetype)initWithString:(NSString *)string attributes:(NSDictionary *)attributes range:(NSRange)range {
    return [self initWithAttributedString:[[NSAttributedString alloc] initWithString:string attributes:attributes] range:range];
}
- (void)dealloc { if (_line) CFRelease(_line); }
- (CGRect)typographicBounds { return _bounds; }
- (CGPoint)glyphOrigin { return _origin; }

- (CGFloat)offsetOf:(NSUInteger)index {
    if (!_line) return 0;
    CFRange r = CTLineGetStringRange(_line);
    CFIndex i = (CFIndex)index + r.location - (CFIndex)_characterRange.location;
    return CTLineGetOffsetForStringIndex(_line, i, NULL);
}
- (CGPoint)locationForCharacterAtIndex:(NSInteger)index { return _line ? CGPointMake([self offsetOf:index], _origin.y) : CGPointZero; }

/* the character whose room holds x */
- (NSInteger)characterAtX:(CGFloat)x fraction:(CGFloat *)fraction {
    if (fraction) *fraction = 0;
    NSUInteger first = _characterRange.location;
    if (!_line || x < 0) return first;
    NSString *s = _attributedString.string;
    for (NSUInteger i = first; i < _contentsEnd; ) {
        NSRange c = [s rangeOfComposedCharacterSequenceAtIndex:i];
        CGFloat a = [self offsetOf:i], b = [self offsetOf:NSMaxRange(c)];
        if (x >= MIN(a, b) && x < MAX(a, b)) {
            if (fraction) *fraction = b > a ? (x - a) / (b - a) : (a - x) / (a - b);
            return i;
        }
        i = NSMaxRange(c);
    }
    if (_simple) return NSNotFound;
    return _contentsEnd;
}
- (NSInteger)characterIndexForPoint:(CGPoint)point { return [self characterAtX:point.x - _origin.x fraction:NULL]; }
- (CGFloat)fractionOfDistanceThroughGlyphForPoint:(CGPoint)point {
    CGFloat f = 0;
    [self characterAtX:point.x - _origin.x fraction:&f];
    return f;
}
- (void)drawAtPoint:(CGPoint)point inContext:(CGContextRef)context {
    if (!_line || !_characterRange.length) return;
    CGPoint base = CGPointMake(point.x + _origin.x, point.y + _origin.y);
    UIFDrawLine(context, _line, base, YES, YES, _bounds.size.height - _origin.y, _bounds.size.height);
    UIFDrawLine(context, _line, base, YES, NO, _bounds.size.height - _origin.y, _bounds.size.height);
}

/* the box of the fonts around the baseline, as wide as the line and that box together; whole numbers in the coordinates of the fragment */
- (CGRect)imageBoundsInFragment {
    if (!_line || !_characterRange.length) return CGRectNull;
    CGRect box = CGRectZero;
    for (id run in (__bridge NSArray *)CTLineGetGlyphRuns(_line)) {
        CTFontRef font = (CTFontRef)CFDictionaryGetValue(CTRunGetAttributes((__bridge CTRunRef)run), kCTFontAttributeName);
        if (!font) font = (__bridge CTFontRef)((__bridge NSDictionary *)CTRunGetAttributes((__bridge CTRunRef)run))[@"NSFont"];
        if (font) box = CGRectUnion(box, CTFontGetBoundingBox(font));
    }
    CGFloat ascent = 0, descent = 0, width = CTLineGetTypographicBounds(_line, &ascent, &descent, NULL);
    CGFloat up = MAX(CGRectGetMaxY(box), ascent), down = MAX(-CGRectGetMinY(box), descent);
    if (_simple) {          /* glyph by glyph: the box stands at the last glyph, not after it */
        CTRunRef run = (__bridge CTRunRef)((__bridge NSArray *)CTLineGetGlyphRuns(_line)).lastObject;
        CFIndex n = run ? CTRunGetGlyphCount(run) : 0;
        if (n) { CGPoint p; CTRunGetPositions(run, CFRangeMake(n - 1, 1), &p); width = p.x; }
    }
    CGRect r = CGRectMake(CGRectGetMinX(box), -down, CGRectGetMaxX(box) + width - CGRectGetMinX(box), up + down);
    CGAffineTransform t = CGAffineTransformScale(CGAffineTransformMakeTranslation(_bounds.origin.x + _origin.x, _bounds.origin.y + _origin.y), 1, -1);
    return CGRectIntegral(CGRectApplyAffineTransform(r, t));
}
@end

@interface NSTextLayoutManager (UIFRendering)
- (void)uifWillDraw:(NSTextLayoutFragment *)fragment;
- (CTLineRef)uifCopyLine:(NSTextLineFragment *)line of:(NSTextLayoutFragment *)fragment CF_RETURNS_RETAINED;
- (void)uifDrawRenderingBackground:(NSTextLineFragment *)line of:(NSTextLayoutFragment *)fragment at:(CGPoint)base inContext:(CGContextRef)context;
@end

@protocol UIFColor
- (CGColorRef)CGColor;
@end

@implementation NSTextLayoutFragment {
@public
    CGFloat _gap;               /* the line spacing below its last line */
    BOOL _validated;            /* the renderingAttributesValidator has seen it */
    NSMutableArray<NSTextLineFragment *> *_lines;
    CGRect _frame;
    NSUInteger _start;          /* in the document */
    __weak NSTextLayoutManager *_manager;
    NSTextElement *_element;    /* the fragment keeps its element */
}
- (instancetype)initWithTextElement:(NSTextElement *)element range:(NSTextRange *)range {
    if ((self = [super init])) { _element = element; _rangeInElement = range ?: element.elementRange; _lines = [NSMutableArray array]; }
    return self;
}
- (NSTextElement *)textElement { return _element; }
- (NSTextLayoutManager *)textLayoutManager { return _manager; }
- (NSArray *)textLineFragments { return [_lines copy]; }
- (CGRect)layoutFragmentFrame { return _frame; }
- (CGFloat)leadingPadding { return 0; }
- (CGFloat)trailingPadding { return 0; }
- (CGFloat)topMargin { return 0; }
- (CGFloat)bottomMargin { return 0; }
- (CGRect)renderingSurfaceBounds {
    CGRect all = CGRectMake(0, 0, _frame.size.width, _frame.size.height);
    for (NSTextLineFragment *l in _lines) {
        CGRect r = [l imageBoundsInFragment];
        if (!CGRectIsNull(r)) all = CGRectUnion(all, r);
    }
    return all;
}
- (void)invalidateLayout { [_lines removeAllObjects]; _frame = CGRectZero; _state = NSTextLayoutFragmentStateNone; _validated = NO; }
/* after -invalidateLayoutForRange: the frame stays */
- (void)uifForget { [_lines removeAllObjects]; _state = NSTextLayoutFragmentStateNone; _validated = NO; }
- (void)uifSetRange:(NSTextRange *)range { _rangeInElement = range; }
- (void)uifLaidOut { _state = NSTextLayoutFragmentStateLayoutAvailable; }
- (void)drawAtPoint:(CGPoint)point inContext:(CGContextRef)context {
    [_manager uifWillDraw:self];
    for (NSTextLineFragment *l in _lines) {
        CGPoint at = CGPointMake(point.x + l->_bounds.origin.x, point.y + l->_bounds.origin.y);
        CTLineRef plain = l->_line, drawn = [_manager uifCopyLine:l of:self];
        if (drawn) {
            l->_line = drawn;
            [_manager uifDrawRenderingBackground:l of:self at:CGPointMake(at.x + l->_origin.x, at.y + l->_origin.y) inContext:context];
        }
        [l drawAtPoint:at inContext:context];
        if (drawn) { l->_line = plain; CFRelease(drawn); }
    }
}
@end

@interface NSTextLayoutFragment (UIFPrivate)
- (void)uifLaidOut;
- (void)uifSetRange:(NSTextRange *)range;
@end

@interface NSObject (UIFLayoutDelegate)
- (NSTextLayoutFragment *)textLayoutManager:(NSTextLayoutManager *)manager textLayoutFragmentForLocation:(id<NSTextLocation>)location inTextElement:(NSTextElement *)element;
@end

/* one line, for segments and caret movement */
typedef struct {
    NSUInteger start, end, contentsEnd;     /* characters of the document */
    CGRect rect;                            /* in the container */
    CGFloat baseline, fragmentX, previousBottom;
} Row;

static NSInteger IndexOf(id<NSTextLocation> location) { return ((NSCountableTextLocation *)location).characterIndex; }
static NSTextRange *Span(NSUInteger a, NSUInteger b) {
    return [[NSTextRange alloc] initWithLocation:[[NSCountableTextLocation alloc] initWithIndex:a] endLocation:[[NSCountableTextLocation alloc] initWithIndex:b]];
}

@implementation NSTextLayoutManager {
    NSMutableArray<NSTextLayoutFragment *> *_fragments;
    NSMutableData *_rows;
    NSMutableArray<NSTextLineFragment *> *_rowLines;
    CGRect _usage;
    CGFloat _keptWidth;
    BOOL _valid;                /* every paragraph is laid out */
    BOOL _laid;                 /* something is */
    BOOL _full;                 /* the container has no room for the rest */
    NSMapTable *_cache;         /* paragraph -> its fragment */
    NSMutableAttributedString *_rendering;      /* the rendering attributes, on a string as long as the text */
}
@synthesize textViewportLayoutController = _viewport, textSelectionNavigation = _navigation, textContainer = _container;

- (instancetype)init {
    if ((self = [super init])) {
        _usesFontLeading = YES;
        _textSelections = @[];
        _fragments = [NSMutableArray array];
        _rows = [NSMutableData data];
        _rowLines = [NSMutableArray array];
        _cache = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality valueOptions:NSPointerFunctionsStrongMemory];
    }
    return self;
}
- (NSTextViewportLayoutController *)textViewportLayoutController {
    if (!_viewport) _viewport = [[NSTextViewportLayoutController alloc] initWithTextLayoutManager:self];
    return _viewport;
}
- (NSTextSelectionNavigation *)textSelectionNavigation {
    if (!_navigation) _navigation = [[NSTextSelectionNavigation alloc] initWithDataSource:self];
    return _navigation;
}
- (void)uifSetContentManager:(NSTextContentManager *)manager { _textContentManager = manager; [self uifInvalidate]; }
- (void)replaceTextContentManager:(NSTextContentManager *)manager {
    NSTextContentManager *old = _textContentManager;
    [old removeTextLayoutManager:self];
    [manager addTextLayoutManager:self];
}
- (void)setTextContainer:(NSTextContainer *)container {
    [(id)_container setTextLayoutManager:nil];
    _container = container;
    [(id)container setTextLayoutManager:self];
    [self uifInvalidate];
}
- (void)textContainerChangedGeometry:(NSTextContainer *)container { [self uifInvalidate]; }
- (void)setUsesFontLeading:(BOOL)v { _usesFontLeading = v; [self uifInvalidate]; }
- (void)uifInvalidate {
    for (NSTextLayoutFragment *f in _cache.objectEnumerator) [f invalidateLayout];
    _valid = NO; _laid = NO; _keptWidth = 0;
}
/* after an edit of a part of the text the width already used stays */
- (void)uifInvalidateKeepingWidth:(BOOL)keep {
    CGFloat width = keep ? MAX(_keptWidth, _laid ? _usage.size.width : 0) : 0;
    if (!keep) [self uifInvalidate];
    _valid = NO;        /* unchanged paragraphs keep their fragments, and those their places */
    _keptWidth = width;
}
- (NSTextRange *)documentRange { return _textContentManager.documentRange ?: Span(0, 0); }

- (void)uifLayout { [self uifLayoutThrough:NSUIntegerMax maxY:CGFLOAT_MAX stack:YES]; }
/* lays out the paragraphs up to the one of number `through`, or until maxY is passed; those laid out before move up or down
 * to follow the ones before them, except in an enumeration that ensures layout, where they keep their places */
- (void)uifLayoutThrough:(NSUInteger)through maxY:(CGFloat)limit stack:(BOOL)stack {
    if (_valid) return;
    [_fragments removeAllObjects];
    [_rowLines removeAllObjects];
    _rows.length = 0;
    _usage = CGRectZero;
    NSTextContainer *tc = _container;
    NSTextContentManager *content = _textContentManager;
    if (!tc || !content) return;
    CGFloat pad = tc.lineFragmentPadding, width = tc.size.width, height = tc.size.height;
    CGFloat room = width > 0 && width < CGFLOAT_MAX / 2 ? MAX(width - 2 * pad, 1) : 0;
    NSUInteger maximum = tc.maximumNumberOfLines;
    NSMutableArray<NSTextParagraph *> *paragraphs = [self uifParagraphs];
    if (maximum || _full)       /* a limited container: what fits depends on all that is before */
        for (NSTextLayoutFragment *f in _cache.objectEnumerator) [f uifForget];
    NSCharacterSet *separators = [NSCharacterSet characterSetWithCharactersInString:@"\n\r\u2029"];
    __block CGFloat y = 0;
    CGFloat gap = 0, previousBottom = 0;
    NSUInteger taken = 0;
    BOOL full = NO, complete = YES;
    for (NSUInteger p = 0; p < paragraphs.count && !full; p++) {
        NSTextParagraph *paragraph = paragraphs[p];
        NSAttributedString *text = paragraph.attributedString;
        NSString *s = text.string;
        NSUInteger length = s.length, start = IndexOf(paragraph.elementRange.location), contents = length;
        while (contents && [separators characterIsMember:[s characterAtIndex:contents - 1]]) contents--;
        BOOL separated = contents < length, last = p + 1 == paragraphs.count;
        NSTextLayoutFragment *f = [self uifFragmentFor:paragraph];
        if (f.state == NSTextLayoutFragmentStateLayoutAvailable && height > 0 && (stack ? y : f->_frame.origin.y) + f->_frame.size.height > height + 0.001) [f uifForget];
        if (f.state == NSTextLayoutFragmentStateLayoutAvailable) {      /* laid out before: its place stays */
            f->_start = start;
            if (stack) f->_frame.origin.y = y;
            [_fragments addObject:f];
            [self uifAddRowsOf:f previous:&previousBottom];
            taken += f->_lines.count;
            gap = f->_gap;
            y = CGRectGetMaxY(f->_frame);
            continue;
        }
        if (p > through || y > limit) { complete = NO; continue; }
        [f->_lines removeAllObjects];
        f->_manager = self;
        f->_start = start;
        f->_validated = NO;
        NSParagraphStyle *style = length ? [text attribute:@"NSParagraphStyle" atIndex:0 effectiveRange:NULL] : nil;
        NSStringDrawingOptions options = NSStringDrawingUsesLineFragmentOrigin | UIFLayoutManagerLines | (_usesFontLeading ? NSStringDrawingUsesFontLeading : 0);
        BOOL flows = tc.exclusionPaths.count != 0;
        CGFloat base = y + (p ? gap + style.paragraphSpacingBefore : 0);
        CGRect (^propose)(CGRect, CGRect *) = ^CGRect(CGRect rect, CGRect *remaining) {
            rect.origin.y += base;
            CGRect r = [tc lineFragmentRectForProposedRect:rect atIndex:start writingDirection:NSWritingDirectionLeftToRight remainingRect:remaining];
            r.origin.y -= base;
            if (remaining && !CGRectIsEmpty(*remaining)) remaining->origin.y -= base;
            return r;
        };
        UIFFlow flow = { propose, width, pad };
        UIFLayout l = flows ? UIFLayoutFlow(text, &flow, options) : UIFLayoutString(text, room, 0, options, 0);
        NSUInteger count = l.count;
        if (!last && count > 1 && !l.lines[count - 1].range.length) count--;    /* the empty line belongs to the end of the text only */
        CGFloat minX = CGFLOAT_MAX, inside = p ? gap + style.paragraphSpacingBefore : 0;
        NSUInteger used = 0;
        NSUInteger covered = 0;
        for (; used < count; used++) {
            UIFLine *u = &l.lines[used];
            CGFloat h = u->height + u->leading;
            if (flows) inside = base - y + u->top;
            if (maximum && taken >= maximum) { full = YES; break; }
            if (height > 0 && y + inside + h > height + 0.001) { full = YES; break; }
            NSTextLineFragment *line = [[NSTextLineFragment alloc] initWithAttributedString:text range:u->range];
            line->_line = (CTLineRef)CFRetain(u->line);
            line->_origin = CGPointMake(0, u->ascent);
            line->_contentsEnd = MAX(MIN(NSMaxRange(u->range), contents), u->range.location);
            /* one line of text, plain geometry (a paragraph style with indents or spacing goes through CoreText's line) */
            line->_simple = used == 0 && (count == 1 || !l.lines[1].range.length) && length - contents <= 1 && !style.headIndent && !style.firstLineHeadIndent
                && !style.tailIndent && !style.lineSpacing && !style.paragraphSpacing && !style.paragraphSpacingBefore;
            CGFloat w = u->range.length ? u->width : 0;
            line->_bounds = CGRectMake(u->x, inside, w, h);
            [f->_lines addObject:line];
            if (u->range.length) minX = MIN(minX, u->x);
            covered = NSMaxRange(u->range);
            inside += h + u->lineSpacing;
            gap = u->lineSpacing;
            taken++;
        }
        UIFLayoutFree(&l);
        if (flows && covered < length) full = YES;        /* no room left beside the paths */
        if (!used) { full = full || flows; break; }
        if (minX == CGFLOAT_MAX || flows) minX = 0;
        CGFloat wide = 0, bottom = 0;
        for (NSTextLineFragment *line in f->_lines) {
            CGRect b = line->_bounds;
            if (line.characterRange.length) b.origin.x -= minX; else b.origin.x = 0;
            line->_bounds = b;
            wide = MAX(wide, CGRectGetMaxX(b));
            bottom = MAX(bottom, CGRectGetMaxY(b));
        }
        f->_frame = CGRectMake(pad + minX, y, wide, bottom + (separated && used == count ? style.paragraphSpacing : 0));
        if (full && covered < length && ((NSTextLineFragment *)f->_lines.lastObject)->_contentsEnd == covered) ((NSTextLineFragment *)f->_lines.lastObject)->_contentsEnd = covered - 1;
        if (full && covered < length) [f uifSetRange:Span(start, start + covered)];
        [f uifLaidOut];
        f->_gap = gap;
        [_fragments addObject:f];
        [self uifAddRowsOf:f previous:&previousBottom];
        y = CGRectGetMaxY(f->_frame);
    }
    _valid = complete && stack;
    _full = full;
    _laid = _fragments.count != 0 || !paragraphs.count;
    if (_fragments.count) _usage.size.width = MAX(_usage.size.width, _keptWidth);
    if (!paragraphs.count) {        /* the room of one line of the default font */
        CTFontRef font = CTFontCreateWithName(CFSTR("Helvetica"), 12, NULL);
        CGFloat a, d, lead;
        UIFFontLineMetrics(font, _usesFontLeading, &a, &d, &lead);
        CFRelease(font);
        _usage = CGRectMake(pad, 0, 0, a + d + lead);
    }
}

- (NSMutableArray<NSTextParagraph *> *)uifParagraphs {
    NSMutableArray<NSTextParagraph *> *paragraphs = [NSMutableArray array];
    [_textContentManager enumerateTextElementsFromLocation:nil options:0 usingBlock:^BOOL(NSTextElement *e) {
        if ([e isKindOfClass:[NSTextParagraph class]]) [paragraphs addObject:(NSTextParagraph *)e];
        return YES;
    }];
    return paragraphs;
}
/* one fragment for a paragraph, kept as long as the paragraph is */
- (NSTextLayoutFragment *)uifFragmentFor:(NSTextParagraph *)paragraph {
    NSTextLayoutFragment *f = [_cache objectForKey:paragraph];
    if (!f) {
        if ([_delegate respondsToSelector:@selector(textLayoutManager:textLayoutFragmentForLocation:inTextElement:)])
            f = [_delegate textLayoutManager:self textLayoutFragmentForLocation:paragraph.elementRange.location inTextElement:paragraph];
        if (!f) f = [[NSTextLayoutFragment alloc] initWithTextElement:paragraph range:paragraph.elementRange];
        f->_manager = self;
        [_cache setObject:f forKey:paragraph];
    }
    if (f.state != NSTextLayoutFragmentStateLayoutAvailable) [f uifSetRange:paragraph.elementRange];
    else if (IndexOf(f.rangeInElement.location) != IndexOf(paragraph.elementRange.location)) {         /* the paragraph moved */
        NSInteger length = IndexOf(f.rangeInElement.endLocation) - IndexOf(f.rangeInElement.location);
        [f uifSetRange:Span(IndexOf(paragraph.elementRange.location), IndexOf(paragraph.elementRange.location) + length)];
    }
    f->_start = IndexOf(paragraph.elementRange.location);
    return f;
}
- (void)uifAddRowsOf:(NSTextLayoutFragment *)f previous:(CGFloat *)previousBottom {
    NSString *s = [self uifString];
    for (NSTextLineFragment *line in f->_lines) {
        NSRange c = line.characterRange;
        CGRect r = CGRectOffset(line->_bounds, f->_frame.origin.x, f->_frame.origin.y);
        Row row = { f->_start + c.location, MIN(f->_start + NSMaxRange(c), s.length), f->_start + line->_contentsEnd, r, line->_origin.y, f->_frame.origin.x, *previousBottom };
        [_rows appendBytes:&row length:sizeof row];
        [_rowLines addObject:line];
        *previousBottom = CGRectGetMaxY(r);
    }
    _usage = _fragments.count > 1 ? CGRectUnion(_usage, f->_frame) : f->_frame;
}

- (CGRect)usageBoundsForTextContainer { return _laid ? _usage : CGRectZero; }
/* the paragraphs up to the range, and the one that follows */
- (void)ensureLayoutForRange:(NSTextRange *)range {
    NSUInteger end = IndexOf(range.endLocation), n = 0;
    for (NSTextParagraph *p in [self uifParagraphs]) {
        if (end <= (NSUInteger)IndexOf(p.elementRange.endLocation)) break;
        n++;
    }
    [self uifLayoutThrough:n + 1 maxY:CGFLOAT_MAX stack:YES];
}
- (void)ensureLayoutForBounds:(CGRect)bounds { [self uifLayoutThrough:NSUIntegerMax maxY:CGRectGetMaxY(bounds) stack:YES]; }
- (void)invalidateLayoutForRange:(NSTextRange *)range {
    NSUInteger a = IndexOf(range.location), b = IndexOf(range.endLocation);
    for (NSTextLayoutFragment *f in _cache.objectEnumerator) {
        if ((NSUInteger)IndexOf(f.rangeInElement.endLocation) <= a || (NSUInteger)IndexOf(f.rangeInElement.location) >= MAX(b, a + 1)) continue;
        [f uifForget];
        _valid = NO;
    }
}

/* rendering attributes: drawing only, never layout */
- (NSMutableAttributedString *)uifRendering {
    NSUInteger length = [self uifString].length;
    if (!_rendering) _rendering = [[NSMutableAttributedString alloc] init];
    if (_rendering.length > length) [_rendering deleteCharactersInRange:NSMakeRange(length, _rendering.length - length)];
    if (_rendering.length < length)
        [_rendering appendAttributedString:[[NSAttributedString alloc] initWithString:[@"" stringByPaddingToLength:length - _rendering.length withString:@" " startingAtIndex:0] attributes:@{}]];
    return _rendering;
}
- (void)uifEdited:(NSRange)range changeInLength:(NSInteger)delta {
    if (!_rendering) return;
    NSUInteger old = range.length - delta;
    if (range.location + old > _rendering.length) return;
    NSString *blank = [@"" stringByPaddingToLength:range.length withString:@" " startingAtIndex:0];
    [_rendering replaceCharactersInRange:NSMakeRange(range.location, old) withAttributedString:[[NSAttributedString alloc] initWithString:blank attributes:@{}]];
}
- (NSRange)uifCharacters:(NSTextRange *)range {
    NSUInteger length = [self uifRendering].length, a = MIN((NSUInteger)IndexOf(range.location), length), b = MIN((NSUInteger)IndexOf(range.endLocation), length);
    return NSMakeRange(a, b > a ? b - a : 0);
}
- (void)addRenderingAttribute:(NSAttributedStringKey)key value:(id)value forTextRange:(NSTextRange *)range {
    NSRange r = [self uifCharacters:range];
    if (value) [_rendering addAttribute:key value:value range:r];
    else [_rendering removeAttribute:key range:r];
}
- (void)removeRenderingAttribute:(NSAttributedStringKey)key forTextRange:(NSTextRange *)range {
    NSRange r = [self uifCharacters:range];
    [_rendering removeAttribute:key range:r];
}
- (void)setRenderingAttributes:(NSDictionary *)attributes forTextRange:(NSTextRange *)range {
    NSRange r = [self uifCharacters:range];
    [_rendering setAttributes:attributes range:r];
}
- (void)invalidateRenderingAttributesForTextRange:(NSTextRange *)range {
    NSRange r = [self uifCharacters:range];
    [_rendering setAttributes:@{} range:r];
    for (NSTextLayoutFragment *f in _cache.objectEnumerator)
        if (NSIntersectionRange(r, NSMakeRange(f->_start, [self uifLengthOf:f])).length) f->_validated = NO;
}
- (NSUInteger)uifLengthOf:(NSTextLayoutFragment *)f { return IndexOf(f.rangeInElement.endLocation) - IndexOf(f.rangeInElement.location); }
- (void)setRenderingAttributesValidator:(void (^)(NSTextLayoutManager *, NSTextLayoutFragment *))validator {
    _renderingAttributesValidator = [validator copy];
    for (NSTextLayoutFragment *f in _cache.objectEnumerator) f->_validated = NO;
}
- (void)uifWillDraw:(NSTextLayoutFragment *)fragment {
    if (!_renderingAttributesValidator || fragment->_validated) return;
    fragment->_validated = YES;
    _renderingAttributesValidator(self, fragment);
}
- (void)enumerateRenderingAttributesFromLocation:(id<NSTextLocation>)location reverse:(BOOL)reverse
    usingBlock:(BOOL (NS_NOESCAPE ^)(NSTextLayoutManager *, NSDictionary *, NSTextRange *))block {
    NSAttributedString *all = [[self uifRendering] copy];
    NSUInteger length = all.length, at = MIN((NSUInteger)IndexOf(location), length);
    while (reverse ? at > 0 : at < length) {
        NSRange run;
        NSDictionary *a = [all attributesAtIndex:reverse ? at - 1 : at longestEffectiveRange:&run inRange:reverse ? NSMakeRange(0, at) : NSMakeRange(at, length - at)];
        at = reverse ? run.location : NSMaxRange(run);
        if (a.count && !block(self, a, Span(run.location, NSMaxRange(run)))) return;
    }
}
/* the line with the rendering attributes of its characters over those of the text, when it has any */
- (CTLineRef)uifCopyLine:(NSTextLineFragment *)line of:(NSTextLayoutFragment *)fragment {
    NSRange c = line.characterRange;
    NSRange r = NSMakeRange(fragment->_start + c.location, c.length);
    if (!c.length || NSMaxRange(r) > _rendering.length) return NULL;
    __block BOOL any = NO;
    NSMutableAttributedString *text = [[line.attributedString attributedSubstringFromRange:c] mutableCopy];
    [_rendering enumerateAttributesInRange:r options:0 usingBlock:^(NSDictionary *a, NSRange run, BOOL *stop) {
        if (!a.count) return;
        any = YES;
        NSMutableDictionary *drawn = [a mutableCopy];
        [drawn removeObjectForKey:@"NSBackgroundColor"];      /* filled apart */
        [drawn removeObjectForKey:@"NSUnderline"];            /* as Apple: a rendering attribute draws no underline */
        [text addAttributes:drawn range:NSMakeRange(run.location - r.location, run.length)];
    }];
    if (!any) return NULL;
    UIFLayout l = UIFLayoutString(text, 0, 0, NSStringDrawingUsesLineFragmentOrigin | UIFLayoutManagerLines, 0);
    CTLineRef made = l.count ? (CTLineRef)CFRetain(l.lines[0].line) : NULL;
    UIFLayoutFree(&l);
    return made;
}
- (void)uifDrawRenderingBackground:(NSTextLineFragment *)line of:(NSTextLayoutFragment *)fragment at:(CGPoint)base inContext:(CGContextRef)context {
    NSRange c = line.characterRange;
    NSRange r = NSMakeRange(fragment->_start + c.location, c.length);
    CGFloat ascent = 0, descent = 0;
    CTLineGetTypographicBounds(line->_line, &ascent, &descent, NULL);
    [_rendering enumerateAttribute:@"NSBackgroundColor" inRange:r options:0 usingBlock:^(id color, NSRange run, BOOL *stop) {
        if (![color respondsToSelector:@selector(CGColor)]) return;
        CGFloat a = CTLineGetOffsetForStringIndex(line->_line, run.location - r.location, NULL);
        CGFloat b = CTLineGetOffsetForStringIndex(line->_line, NSMaxRange(run) - r.location, NULL);
        CGContextSaveGState(context);
        CGContextSetFillColorWithColor(context, [(id<UIFColor>)color CGColor]);
        CGContextFillRect(context, CGRectMake(floor(base.x + a), base.y - ascent, floor(base.x + b) - floor(base.x + a), ascent + descent));
        CGContextRestoreGState(context);
    }];
}

- (NSTextLayoutFragment *)textLayoutFragmentForPosition:(CGPoint)position {
    [self uifLayout];
    for (NSTextLayoutFragment *f in _fragments) if (position.y < CGRectGetMaxY(f->_frame)) return f;
    return nil;
}
- (NSTextLayoutFragment *)textLayoutFragmentForLocation:(id<NSTextLocation>)location {
    [self uifLayout];
    for (NSTextLayoutFragment *f in _fragments) if ([f.rangeInElement containsLocation:location]) return f;
    return nil;
}
- (id<NSTextLocation>)enumerateTextLayoutFragmentsFromLocation:(id<NSTextLocation>)location options:(NSTextLayoutFragmentEnumerationOptions)options
                                                    usingBlock:(BOOL (NS_NOESCAPE ^)(NSTextLayoutFragment *))block {
    BOOL reverse = (options & NSTextLayoutFragmentEnumerationOptionsReverse) != 0;
    if (options & (NSTextLayoutFragmentEnumerationOptionsEnsuresLayout | NSTextLayoutFragmentEnumerationOptionsEstimatesSize)) [self uifLayoutThrough:NSUIntegerMax maxY:CGFLOAT_MAX stack:NO];
    NSMutableArray<NSTextLayoutFragment *> *all = [NSMutableArray array];
    if (_full) [all addObjectsFromArray:_fragments];      /* what does not fit has no fragment */
    else for (NSTextParagraph *p in [self uifParagraphs]) [all addObject:[self uifFragmentFor:p]];
    NSInteger at = location ? IndexOf(location) : reverse ? NSIntegerMax : 0;
    id<NSTextLocation> end = nil;
    for (NSUInteger n = 0; n < all.count; n++) {
        NSTextLayoutFragment *f = all[reverse ? all.count - 1 - n : n];
        if (reverse ? IndexOf(f.rangeInElement.location) >= at : IndexOf(f.rangeInElement.endLocation) <= at) continue;
        end = reverse ? f.rangeInElement.location : f.rangeInElement.endLocation;
        if (!block(f)) break;
    }
    return end;
}

/* the x of a character of a row, in the container */
static CGFloat XOf(const Row *row, NSTextLineFragment *line, NSUInteger index) {
    return row->rect.origin.x + [line offsetOf:line.characterRange.location + (index - row->start)];
}

- (void)enumerateTextSegmentsInRange:(NSTextRange *)range type:(NSTextLayoutManagerSegmentType)type options:(NSUInteger)options
                          usingBlock:(BOOL (NS_NOESCAPE ^)(NSTextRange *, CGRect, CGFloat, NSTextContainer *))block {
    [self uifLayout];
    NSTextContainer *tc = _container;
    const Row *rows = _rows.bytes;
    NSUInteger count = _rowLines.count, a = IndexOf(range.location), b = IndexOf(range.endLocation);
    BOOL empty = a == b, standard = type == NSTextLayoutManagerSegmentTypeStandard, any = NO;
    CGFloat pad = tc.lineFragmentPadding, edge = tc.size.width - pad, bottom = 0;
    for (NSUInteger i = 0; i < count; i++) {
        const Row *row = &rows[i];
        NSTextLineFragment *line = _rowLines[i];
        BOOL final = i + 1 == count;
        NSUInteger s = MAX(a, row->start), e = MIN(b, row->end);
        BOOL here = empty ? a >= row->start && (a < row->end || final) : s < e;
        /* the empty line after a final separator, for a range that reaches it */
        if (!empty && !here && final && row->start == row->end && b == row->start && a < b && standard) { s = e = b; here = YES; }
        if (!here) continue;
        CGFloat x0 = XOf(row, line, s), x1 = XOf(row, line, MIN(e, MAX(row->contentsEnd, row->start)));
        CGRect r = CGRectMake(x0, row->rect.origin.y, x1 - x0, row->rect.size.height);
        if (empty) {
            r.size.width = 0;
            if (standard) r.origin.x = x0 - row->rect.origin.x + row->fragmentX;
        } else if (!standard) {
            BOOL goesOn = b > row->end || (b == row->end && row->contentsEnd < row->end);
            if (any) {
                r.origin.x = pad;
                r.origin.y = bottom;
                r.size.height = CGRectGetMaxY(row->rect) - bottom;
            }
            r.size.width = (goesOn ? edge : x1) - r.origin.x;
        }
        any = YES;
        bottom = CGRectGetMaxY(row->rect);
        if (!block(Span(s, e), r, row->baseline, tc)) return;
        /* the last line of a text without a final separator is told again for a standard range that ends with the text */
        if (standard && !empty && final && row->start < row->end && e == b && b == row->end && row->contentsEnd == row->end && row->end == [self uifString].length)
            if (!block(Span(s, e), r, row->baseline, tc)) return;
    }
}

- (void)replaceContentsInRange:(NSTextRange *)range withTextElements:(NSArray<NSTextElement *> *)elements {
    NSMutableAttributedString *all = [[NSMutableAttributedString alloc] init];
    for (NSTextElement *e in elements) if ([e isKindOfClass:[NSTextParagraph class]]) [all appendAttributedString:((NSTextParagraph *)e).attributedString];
    [self replaceContentsInRange:range withAttributedString:all];
}
- (void)replaceContentsInRange:(NSTextRange *)range withAttributedString:(NSAttributedString *)string {
    NSTextContentStorage *content = (NSTextContentStorage *)_textContentManager;
    if (![content isKindOfClass:[NSTextContentStorage class]]) return;
    NSRange r = NSMakeRange(IndexOf(range.location), IndexOf(range.endLocation) - IndexOf(range.location));
    [content performEditingTransactionUsingBlock:^{ [content.textStorage replaceCharactersInRange:r withAttributedString:string]; }];
}

- (NSString *)uifString { return ((NSTextContentStorage *)_textContentManager).attributedString.string ?: @""; }
- (NSUInteger)uifRowOf:(NSUInteger)index {
    [self uifLayout];
    const Row *rows = _rows.bytes;
    for (NSUInteger i = 0; i < _rowLines.count; i++) if (index < rows[i].end) return i;
    return _rowLines.count ? _rowLines.count - 1 : NSNotFound;
}
- (NSRange)uifLineRangeAt:(NSUInteger)index contentsEnd:(NSUInteger *)contentsEnd {
    NSUInteger i = [self uifRowOf:index];
    if (i == NSNotFound) { if (contentsEnd) *contentsEnd = 0; return NSMakeRange(0, 0); }
    const Row *row = (const Row *)_rows.bytes + i;
    if (contentsEnd) *contentsEnd = row->contentsEnd;
    return NSMakeRange(row->start, row->end - row->start);
}
- (CGFloat)uifXOfCharacter:(NSUInteger)index {
    NSUInteger i = [self uifRowOf:index];
    return i == NSNotFound ? 0 : XOf((const Row *)_rows.bytes + i, _rowLines[i], index);
}
/* the caret position of a row nearest to x */
- (NSUInteger)uifIndexInRow:(NSUInteger)i atX:(CGFloat)x {
    const Row *row = (const Row *)_rows.bytes + i;
    NSString *s = [self uifString];
    NSUInteger best = row->start, limit = row->contentsEnd;
    if (row->contentsEnd == row->end && i + 1 < _rowLines.count && limit > row->start) limit--;    /* a wrapped line: its end is the next line's start */
    CGFloat distance = CGFLOAT_MAX;
    for (NSUInteger c = row->start; ; ) {
        CGFloat d = fabs(XOf(row, _rowLines[i], c) - x);
        if (d < distance) { distance = d; best = c; }
        if (c >= limit) break;
        c = NSMaxRange([s rangeOfComposedCharacterSequenceAtIndex:c]);
    }
    return best;
}
/* on the line of index, the location nearest to x */
- (NSUInteger)uifIndexFrom:(NSUInteger)index atX:(CGFloat)x {
    NSUInteger i = [self uifRowOf:index];
    return i == NSNotFound ? index : [self uifIndexInRow:i atX:x];
}
- (NSUInteger)uifIndexByMovingFrom:(NSUInteger)index lines:(NSInteger)delta x:(CGFloat)x {
    NSUInteger i = [self uifRowOf:index];
    if (i == NSNotFound) return index;
    if (delta < 0 && i == 0) return 0;
    if (delta > 0 && i + 1 >= _rowLines.count) return [self uifString].length;
    return [self uifIndexInRow:i + delta atX:x];
}
- (NSUInteger)uifIndexForPoint:(CGPoint)point affinity:(NSTextSelectionAffinity *)affinity {
    [self uifLayout];
    const Row *rows = _rows.bytes;
    *affinity = NSTextSelectionAffinityUpstream;
    for (NSUInteger i = 0; i < _rowLines.count; i++) {
        if (point.y >= CGRectGetMaxY(rows[i].rect)) continue;
        NSUInteger c = [self uifIndexInRow:i atX:point.x];
        if (point.x < CGRectGetMaxX(rows[i].rect)) *affinity = NSTextSelectionAffinityDownstream;
        return c;
    }
    return [self uifString].length;
}
@end

@implementation NSTextViewportLayoutController
- (instancetype)initWithTextLayoutManager:(NSTextLayoutManager *)manager {
    if ((self = [super init])) _textLayoutManager = manager;
    return self;
}
- (void)layoutViewport {
    id<NSTextViewportLayoutControllerDelegate> d = _delegate;
    NSTextLayoutManager *m = _textLayoutManager;
    if (!d || !m) return;
    if ([d respondsToSelector:@selector(textViewportLayoutControllerWillLayout:)]) [d textViewportLayoutControllerWillLayout:self];
    CGRect bounds = [d viewportBoundsForTextViewportLayoutController:self];
    _viewportBounds = bounds;
    __block id<NSTextLocation> first = nil, last = nil;
    [m enumerateTextLayoutFragmentsFromLocation:nil options:NSTextLayoutFragmentEnumerationOptionsEnsuresLayout usingBlock:^BOOL(NSTextLayoutFragment *f) {
        CGRect r = f.layoutFragmentFrame;
        if (CGRectGetMaxY(r) <= CGRectGetMinY(bounds)) return YES;
        if (CGRectGetMinY(r) >= CGRectGetMaxY(bounds)) return NO;
        if (!first) first = f.rangeInElement.location;
        last = f.rangeInElement.endLocation;
        [d textViewportLayoutController:self configureRenderingSurfaceForTextLayoutFragment:f];
        return YES;
    }];
    _viewportRange = first ? [[NSTextRange alloc] initWithLocation:first endLocation:last] : nil;
    if ([d respondsToSelector:@selector(textViewportLayoutControllerDidLayout:)]) [d textViewportLayoutControllerDidLayout:self];
}
- (void)adjustViewportByVerticalOffset:(CGFloat)offset { _viewportBounds.origin.y += offset; }
- (CGFloat)relocateViewportToTextLocation:(id<NSTextLocation>)location {
    NSTextLayoutFragment *f = [_textLayoutManager textLayoutFragmentForLocation:location];
    CGFloat y = f.layoutFragmentFrame.origin.y;
    _viewportBounds.origin.y = y;
    return y;
}
@end
