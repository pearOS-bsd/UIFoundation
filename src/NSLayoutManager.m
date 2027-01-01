/* NSLayoutManager.m -- TextKit 1 over UIFTypesetter.  BSD-2-Clause, compiled with ARC.
 * The whole text is laid out again after a change (contiguous layout); glyph indexes are CoreText's glyphs in character order, each
 * paragraph separator one glyph.  Geometry as observed with test/layout_probe.m on Apple's. */
#import "NSLayoutManager.h"
#import "NSParagraphStyle.h"
#import "UIFTypesetter.h"
#import "NSTextAttachment.h"
#import "NSTextTable.h"
#import "NSTextTableBlock.h"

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
    NSUInteger _asked;        /* characters that layout was asked for, with non-contiguous layout */
    NSMapTable *_blocks;      /* block or table to NSData of BlockRects */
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
    [_blocks removeAllObjects];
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
- (void)processEditingForTextStorage:(NSTextStorage *)storage edited:(NSUInteger)mask range:(NSRange)range changeInLength:(NSInteger)delta invalidatedRange:(NSRange)invalidated { _asked = 0; [self forget]; }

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
    /* a character inside a ligature has a glyph of its own, empty, where the ligature ends (as Apple's layout manager answers) */
    NSUInteger found = _glyphCount, k = first;
    for (NSUInteger c = range.location; c < covered; c++) {
        while (k < found && _glyphs[k].character < c) k++;
        if ((k >= found || _glyphs[k].character != c) && !CFStringIsSurrogateLowCharacter([s characterAtIndex:c]))
            [self addGlyph:(Glyph){ c, k < found ? _glyphs[k].x : end, 0, 0xFFFF }];
    }
    if (_glyphCount != found) qsort(_glyphs + first, _glyphCount - first, sizeof *_glyphs, ByCharacter);
    for (NSUInteger c = covered; c < NSMaxRange(range); c++) {
        unichar u = [s characterAtIndex:c];
        if (u == '\n' || u == '\r' || u == 0x2029 || u == 0x2028) [self addGlyph:(Glyph){ c, end, 0, 0 }];
    }
}

/* the rectangles of a table or of one of its cells */
typedef struct { CGRect layout, bounds; NSUInteger first, end; } BlockRects;

/* the boxes of a block round its content (edges: 0 left, 1 top, 2 right, 3 bottom): percentages are of the width of the table, every value is
 * rounded up, then the borders of a table that collapses them are halved (-[NSTextBlockLayoutHelper initWithTextBlock:...]) */
typedef struct { CGFloat margin[4], border[4], padding[4], width; } Boxes;
static CGFloat Measure(CGFloat v, NSTextBlockValueType type, CGFloat whole) {
    return ceil(MAX(type == NSTextBlockPercentageValueType ? whole / 100 * v : v, 0));
}
static Boxes BoxesOf(NSTextBlock *b, CGFloat whole, BOOL collapse) {
    Boxes x;
    for (int e = 0; e < 4; e++) {
        x.margin[e] = Measure([b widthForLayer:NSTextBlockMargin edge:e], [b widthValueTypeForLayer:NSTextBlockMargin edge:e], whole);
        x.border[e] = Measure([b widthForLayer:NSTextBlockBorder edge:e], [b widthValueTypeForLayer:NSTextBlockBorder edge:e], whole) * (collapse ? 0.5 : 1);
        x.padding[e] = Measure([b widthForLayer:NSTextBlockPadding edge:e], [b widthValueTypeForLayer:NSTextBlockPadding edge:e], whole);
    }
    x.width = Measure(b.contentWidth, b.contentWidthValueType, whole);
    return x;
}
static CGFloat Around(const Boxes *b, int e) { return b->margin[e] + b->border[e] + b->padding[e]; }

typedef struct { NSTextTableBlock *__unsafe_unretained block; NSRange range; Boxes boxes; CGRect bounds, layout; CGFloat height, baseline; NSUInteger line, lineEnd; } Cell;

static NSTextTableBlock *CellAt(NSAttributedString *text, NSUInteger at) {
    for (id b in [(NSParagraphStyle *)[text attribute:@"NSParagraphStyle" atIndex:at effectiveRange:NULL] textBlocks])
        if ([b isKindOfClass:[NSTextTableBlock class]]) return b;
    return nil;
}

typedef struct { CGFloat x, width, height, pad; NSUInteger container, taken; BOOL full; } Room;

/* lays the characters of a range out in a column from *y; answers where it stopped */
- (NSUInteger)lay:(NSRange)range room:(Room *)room y:(CGFloat *)y {
    NSTextStorage *text = _textStorage;
    NSUInteger start = range.location, at = start, length = text.length;
    NSTextContainer *tc = _containers[room->container];
    NSAttributedString *part = start || range.length < length ? [text attributedSubstringFromRange:range] : text;
    CGFloat pad = room->pad, width = room->width;
    NSStringDrawingOptions options = NSStringDrawingUsesLineFragmentOrigin | UIFLayoutManagerLines | (_usesFontLeading ? NSStringDrawingUsesFontLeading : 0);
    BOOL flows = tc.exclusionPaths.count && room->x == 0;
    CGFloat base = *y, lowest = *y;
    CGRect (^propose)(CGRect, CGRect *) = ^CGRect(CGRect rect, CGRect *remaining) {
        rect.origin.y += base;
        CGRect r = [tc lineFragmentRectForProposedRect:rect atIndex:start writingDirection:NSWritingDirectionLeftToRight remainingRect:remaining];
        r.origin.y -= base;
        if (remaining && !CGRectIsEmpty(*remaining)) remaining->origin.y -= base;
        return r;
    };
    UIFFlow flow = { propose, width, pad };
    UIFLayout l = flows ? UIFLayoutFlow(part, &flow, options)
        : UIFLayoutString(part, width > 0 && width < CGFLOAT_MAX / 2 ? MAX(width - 2 * pad, 1) : 0, 0, options, 0);
    for (NSUInteger i = 0; i < l.count; i++) {
        UIFLine *u = &l.lines[i];
        BOOL last = i + 1 == l.count;
        if (!u->range.length && NSMaxRange(range) < length) break;      /* the empty line is of the end of the text */
        CGFloat h = u->height, rectHeight = h + (last ? 0 : u->lineSpacing + u->after), before = u->before;
        if (flows) *y = base + u->top - before;
        if (room->height > 0 && *y + before + h > room->height + 0.001) { room->full = YES; break; }
        if (tc.maximumNumberOfLines && room->taken >= tc.maximumNumberOfLines) { room->full = YES; break; }
        CGFloat full = CTLineGetTypographicBounds(u->line, NULL, NULL, NULL);
        if (u->range.length == 0) full = 0;
        CGFloat x = pad + u->x, w = MIN(full, u->width);
        CGRect frame = CGRectMake(room->x, *y, width, before + rectHeight);
        CGRect used = CGRectMake(room->x + x - pad, *y + before, w + 2 * pad, h + (last ? 0 : u->lineSpacing));
        if (flows) { frame.origin.x = u->fragmentX; frame.size.width = u->fragmentWidth; }
        if (u->range.length == 0) {         /* the empty line after a final separator, or of an empty text */
            _extra = frame; _extraUsed = used; _extraContainer = tc;
            break;
        }
        if (_lineCount == _lineRoom) _lines = realloc(_lines, (_lineRoom = _lineRoom ? _lineRoom * 2 : 16) * sizeof *_lines);
        NSUInteger first = _glyphCount;
        [self glyphsOfLine:u->line range:NSMakeRange(start + u->range.location, u->range.length) offset:start];
        _lines[_lineCount++] = (Fragment){ first, _glyphCount - first, room->container, frame, used, before + u->ascent, (CTLineRef)CFRetain(u->line), room->x + x };
        *y += before + rectHeight;
        lowest = MAX(lowest, *y);
        at = start + NSMaxRange(u->range);
        room->taken++;
    }
    if (flows) {
        *y = lowest;
        if (at < NSMaxRange(range)) room->full = YES;     /* no room left beside the paths */
    }
    UIFLayoutFree(&l);
    return at;
}

- (void)keep:(BlockRects)rects for:(NSTextBlock *)block {
    if (!_blocks) _blocks = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality | NSPointerFunctionsStrongMemory valueOptions:NSPointerFunctionsStrongMemory];
    [_blocks setObject:[NSData dataWithBytes:&rects length:sizeof rects] forKey:block];
}

/* A table of one level, row by row, with the widths of -[NSTextTable rectForBlock:layoutAtPoint:inRect:textContainer:characterRange:]: a row
 * holds the cells that start in it and those of earlier rows that reach into it; cells with a width keep it (scaled down together when they do
 * not fit), the others share what is left by their column spans; a cell starts where the cells left of it end.  A row ends below the tallest of
 * the cells that end in it.  Vertical alignment moves the lines of a shorter cell down (test/table_probe.m). */
- (NSUInteger)layTable:(NSTextTable *)table at:(NSUInteger)at room:(Room *)room y:(CGFloat *)y {
    NSTextStorage *text = _textStorage;
    NSString *s = text.string;
    NSUInteger length = s.length, count = 0, space = 0;
    Cell *cells = NULL;
    while (at < length) {
        NSTextTableBlock *block = CellAt(text, at);
        if (!block || block.table != table) break;
        NSUInteger end = at;
        while (end < length && CellAt(text, end) == block) end = NSMaxRange([s paragraphRangeForRange:NSMakeRange(end, 0)]);
        if (count == space) cells = realloc(cells, (space = space ? space * 2 : 16) * sizeof *cells);
        cells[count++] = (Cell){ .block = block, .range = NSMakeRange(at, end - at) };
        at = end;
    }
    Room outer = *room;
    CGFloat pad = outer.pad, inner = MAX(outer.width - 2 * pad, 1), top = *y;
    BOOL collapse = table.collapsesBorders;
    CGFloat offset = collapse ? 0.5 : 0;
    Boxes own = BoxesOf(table, inner, collapse);
    CGFloat whole = table.contentWidth > 0 ? own.width : MAX(inner - Around(&own, 0) - Around(&own, 2), 1);
    CGFloat left = pad + offset + Around(&own, 0), right = left + whole, rowTop = top + offset + Around(&own, 1), bottom = rowTop;
    for (NSUInteger i = 0; i < count; i++) cells[i].boxes = BoxesOf(cells[i].block, whole, collapse);
    for (NSUInteger first = 0, next = 0; first < count && !room->full; first = next) {
        NSInteger row = cells[first].block.startingRow;
        for (next = first; next < count && cells[next].block.startingRow == row; next++) {}
        CGFloat fixed = 0, shares = 0;
        for (NSUInteger i = 0; i < next; i++) {
            if (cells[i].block.startingRow + MAX(cells[i].block.rowSpan, 1) <= row) continue;
            Boxes *b = &cells[i].boxes;
            if (b->width > 0) fixed += Around(b, 0) + b->width + Around(b, 2);
            else shares += cells[i].block.columnSpan;
        }
        for (NSUInteger i = first; i < next; i++) {
            Cell *c = &cells[i];
            Boxes *b = &c->boxes;
            CGFloat l = Around(b, 0), r = Around(b, 2), span = c->block.columnSpan, total;
            if (b->width > 0) {
                total = l + b->width + r;
                if (fixed > whole + 0.001) total = floor((whole - shares) * total / MAX(fixed, 1));
            } else {
                total = floor((whole - fixed) * span / MAX(span, shares));
            }
            CGFloat content = MAX(span, total - l - r), x = left;
            for (NSUInteger j = 0; j < i; j++)
                if (cells[j].block.startingRow + MAX(cells[j].block.rowSpan, 1) > row && cells[j].block.startingColumn < c->block.startingColumn)
                    x = MAX(x, CGRectGetMaxX(cells[j].bounds));
            if (x + l + content + r > right + 0.001) content = MAX(1, right - x - l - r);
            CGFloat contentY = rowTop + Around(b, 1), cy = contentY;
            Room inside = { outer.x + x + l - pad, content + 2 * pad, outer.height, pad, outer.container, room->taken, NO };
            c->line = _lineCount;
            [self lay:c->range room:&inside y:&cy];
            room->taken = inside.taken;
            if (inside.full) room->full = YES;
            c->lineEnd = _lineCount;
            c->height = cy - contentY;
            c->baseline = c->lineEnd > c->line ? _lines[c->line].baseline : 0;
            c->bounds = CGRectMake(outer.x + x, rowTop, l + content + r, Around(b, 1) + c->height + Around(b, 3));
            c->layout = CGRectMake(outer.x + x + l, contentY, content, MAX(outer.height - contentY + offset, 0));
        }
        /* cells aligned on their baselines move down to the lowest of them first */
        CGFloat baseline = 0;
        for (NSUInteger i = first; i < next; i++)
            if (cells[i].block.verticalAlignment == NSTextBlockBaselineAlignment) baseline = MAX(baseline, cells[i].baseline);
        for (NSUInteger i = first; i < next; i++) {
            Cell *c = &cells[i];
            if (c->block.verticalAlignment != NSTextBlockBaselineAlignment || c->baseline >= baseline) continue;
            for (NSUInteger k = c->line; k < c->lineEnd; k++) { _lines[k].rect.origin.y += baseline - c->baseline; _lines[k].used.origin.y += baseline - c->baseline; }
            c->bounds.size.height += baseline - c->baseline;
        }
        bottom = rowTop;
        for (NSUInteger i = 0; i < next; i++)
            if (cells[i].block.startingRow + MAX(cells[i].block.rowSpan, 1) - 1 == row || (next == count && cells[i].block.startingRow + cells[i].block.rowSpan > row))
                bottom = MAX(bottom, CGRectGetMaxY(cells[i].bounds));
        for (NSUInteger i = 0; i < next; i++) {
            Cell *c = &cells[i];
            NSInteger last = c->block.startingRow + MAX(c->block.rowSpan, 1) - 1;
            if (last != row && !(next == count && last > row)) continue;
            CGFloat spare = bottom - CGRectGetMaxY(c->bounds);
            CGFloat down = c->block.verticalAlignment == NSTextBlockMiddleAlignment ? spare / 2 : c->block.verticalAlignment == NSTextBlockBottomAlignment ? spare : 0;
            if (down > 0)
                for (NSUInteger k = c->line; k < c->lineEnd; k++) { _lines[k].rect.origin.y += down; _lines[k].used.origin.y += down; }
            c->bounds.size.height = bottom - c->bounds.origin.y;
            [self keep:(BlockRects){ c->layout, c->bounds, c->range.location, NSMaxRange(c->range) } for:c->block];
        }
        rowTop = bottom;
    }
    if (count) {
        CGRect bounds = CGRectMake(outer.x + pad, top, table.contentWidth > 0 ? whole + Around(&own, 0) + Around(&own, 2) : inner, bottom + Around(&own, 3) - top);
        CGRect layout = CGRectMake(outer.x + left, top + offset + Around(&own, 1), whole, MAX(outer.height - top, 0));
        [self keep:(BlockRects){ layout, bounds, cells[0].range.location, NSMaxRange(cells[count - 1].range) } for:table];
    }
    *y = bottom;
    free(cells);
    return at;
}

- (BlockRects)rectsOf:(NSTextBlock *)block {
    [self layout];
    BlockRects r = { CGRectZero, CGRectZero, 0, 0 };
    [(NSData *)[_blocks objectForKey:block] getBytes:&r length:sizeof r];
    return r;
}
- (CGRect)layoutRectForTextBlock:(NSTextBlock *)block glyphRange:(NSRange)range { return [self rectsOf:block].layout; }
- (CGRect)boundsRectForTextBlock:(NSTextBlock *)block glyphRange:(NSRange)range { return [self rectsOf:block].bounds; }
- (CGRect)rect:(BOOL)bounds ofBlock:(NSTextBlock *)block atIndex:(NSUInteger)glyph effectiveRange:(NSRangePointer)effective {
    BlockRects r = [self rectsOf:block];
    NSUInteger c = glyph < _glyphCount ? _glyphs[glyph].character : NSNotFound;
    if (c < r.first || c >= r.end) { if (effective) *effective = NSMakeRange(NSNotFound, 0); return CGRectZero; }
    if (effective) *effective = [self glyphRangeForCharacterRange:NSMakeRange(r.first, r.end - r.first) actualCharacterRange:NULL];
    return bounds ? r.bounds : r.layout;
}
- (CGRect)layoutRectForTextBlock:(NSTextBlock *)block atIndex:(NSUInteger)glyph effectiveRange:(NSRangePointer)range { return [self rect:NO ofBlock:block atIndex:glyph effectiveRange:range]; }
- (CGRect)boundsRectForTextBlock:(NSTextBlock *)block atIndex:(NSUInteger)glyph effectiveRange:(NSRangePointer)range { return [self rect:YES ofBlock:block atIndex:glyph effectiveRange:range]; }

/* tables behind their cells, each block drawn by itself */
- (void)drawBlocks:(NSRange)range at:(CGPoint)origin {
    if (!_blocks.count) return;
    NSRange chars = [self characterRangeForGlyphRange:range actualGlyphRange:NULL];
    NSMutableArray *order = [NSMutableArray array];
    for (NSTextBlock *b in _blocks) {
        BlockRects r = [self rectsOf:b];
        if (r.first < NSMaxRange(chars) && r.end > chars.location) [order addObject:b];
    }
    [order sortUsingComparator:^NSComparisonResult(id a, id b) {
        BOOL x = [a isKindOfClass:[NSTextTable class]], y = [b isKindOfClass:[NSTextTable class]];
        if (x != y) return x ? NSOrderedAscending : NSOrderedDescending;
        NSUInteger p = [self rectsOf:a].first, q = [self rectsOf:b].first;
        return p < q ? NSOrderedAscending : p > q ? NSOrderedDescending : NSOrderedSame;
    }];
    for (NSTextBlock *b in order) {
        BlockRects r = [self rectsOf:b];
        [b drawBackgroundWithFrame:CGRectOffset(r.bounds, origin.x, origin.y) inView:nil characterRange:NSMakeRange(r.first, r.end - r.first) layoutManager:self];
    }
}

- (void)layout {
    if (_valid) return;
    [self forget];
    _valid = YES;
    if (!_containers.count) return;
    NSTextStorage *text = _textStorage;
    NSString *s = text.string;
    NSUInteger length = text.length, at = 0;
    BOOL wantExtra = !length || [[NSCharacterSet characterSetWithCharactersInString:@"\n\r\u2028\u2029"] characterIsMember:[s characterAtIndex:length - 1]];
    for (NSUInteger c = 0; c < _containers.count && (at < length || (c == 0 && !length) || (wantExtra && !_extraContainer)); c++) {
        NSTextContainer *tc = _containers[c];
        Room room = { 0, tc.size.width, tc.size.height, tc.lineFragmentPadding, c, 0, NO };
        CGFloat y = 0;
        do {
            NSTextTableBlock *cell = at < length ? CellAt(text, at) : nil;
            if (cell) { at = [self layTable:cell.table at:at room:&room y:&y]; continue; }
            NSUInteger end = at;
            while (end < length && !CellAt(text, end)) end = NSMaxRange([s paragraphRangeForRange:NSMakeRange(end, 0)]);
            at = [self lay:NSMakeRange(at, end - at) room:&room y:&y];
        } while (!room.full && (at < length || (wantExtra && !_extraContainer && length)));
        if (!length) break;
    }
    if (at < length) {          /* what no container has room for has its glyphs too */
        CTLineRef rest = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)[text attributedSubstringFromRange:NSMakeRange(at, length - at)]);
        [self glyphsOfLine:rest range:NSMakeRange(at, length - at) offset:at];
        CFRelease(rest);
    }
}

/* Layout is always whole; with non-contiguous layout allowed, what was not asked for still counts as not laid out (as Apple's answers). */
- (BOOL)hasNonContiguousLayout { return _allowsNonContiguousLayout; }
- (NSUInteger)firstUnlaidCharacterIndex { return _allowsNonContiguousLayout ? _asked : (_valid ? _textStorage.length : 0); }
- (NSUInteger)firstUnlaidGlyphIndex { NSUInteger c = self.firstUnlaidCharacterIndex; return c ? [self glyphIndexForCharacterAtIndex:c] : 0; }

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
- (void)ensureLayoutForTextContainer:(NSTextContainer *)c { [self layout]; _asked = _textStorage.length; }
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
    CGFloat x = f->x - f->rect.origin.x + _glyphs[g].x, width = f->rect.size.width;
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

- (CGRect)lineFragmentRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRange *)range withoutAdditionalLayout:(BOOL)flag { return [self lineFragmentRectForGlyphAtIndex:g effectiveRange:range]; }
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
    for (NSUInteger i = 0; i < _lineCount; i++)
        if (_lines[i].container == c && CGRectContainsPoint(_lines[i].rect, point)) { f = &_lines[i]; below = NO; break; }
    /* beside the cells of a row: the nearest of them */
    if (f && !CGRectContainsPoint(f->rect, point) && point.y >= CGRectGetMinY(f->rect) && point.y < CGRectGetMaxY(f->rect)) {
        CGFloat best = CGFLOAT_MAX;
        for (NSUInteger i = 0; i < _lineCount; i++) {
            CGRect r = _lines[i].rect;
            if (_lines[i].container != c || point.y < CGRectGetMinY(r) || point.y >= CGRectGetMaxY(r)) continue;
            CGFloat d = point.x < r.origin.x ? r.origin.x - point.x : point.x - CGRectGetMaxX(r);
            if (d < best) { best = d; f = &_lines[i]; below = NO; }
        }
    }
    CGFloat part = 0;
    NSUInteger g = 0;
    /* above the first line: its first glyph */
    if (f && point.y < CGRectGetMinY(f->rect)) { if (fraction) *fraction = 0; return f->first; }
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
    if (background) [self drawBlocks:range at:origin];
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
