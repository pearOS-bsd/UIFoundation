/* NSTextSelection and NSTextSelectionNavigation over our layout manager (left to right text).  BSD-2-Clause, compiled with ARC.
 * Where each destination goes: test/textkit2_probe.m on macOS 26.7.2. */
#import "NSTextKit2.h"

static NSInteger IndexOf(id<NSTextLocation> location) { return ((NSCountableTextLocation *)location).characterIndex; }
static NSTextRange *Span(NSUInteger a, NSUInteger b) {
    return [[NSTextRange alloc] initWithLocation:[[NSCountableTextLocation alloc] initWithIndex:a] endLocation:[[NSCountableTextLocation alloc] initWithIndex:b]];
}

@interface NSTextSelection ()
@property (nullable, strong) NSNumber *uifAnchor;       /* the end that stays while the selection is extended */
@end

@implementation NSTextSelection
- (instancetype)initWithRanges:(NSArray<NSTextRange *> *)ranges affinity:(NSTextSelectionAffinity)affinity granularity:(NSTextSelectionGranularity)granularity {
    if ((self = [super init])) { _textRanges = [ranges copy]; _affinity = affinity; _granularity = granularity; _typingAttributes = @{}; }
    return self;
}
- (instancetype)initWithRange:(NSTextRange *)range affinity:(NSTextSelectionAffinity)affinity granularity:(NSTextSelectionGranularity)granularity {
    return [self initWithRanges:@[ range ] affinity:affinity granularity:granularity];
}
- (instancetype)initWithLocation:(id<NSTextLocation>)location affinity:(NSTextSelectionAffinity)affinity {
    return [self initWithRange:[[NSTextRange alloc] initWithLocation:location] affinity:affinity granularity:NSTextSelectionGranularityCharacter];
}
- (NSTextSelection *)textSelectionWithTextRanges:(NSArray<NSTextRange *> *)ranges {
    NSTextSelection *s = [[NSTextSelection alloc] initWithRanges:ranges affinity:_affinity granularity:_granularity];
    s.typingAttributes = _typingAttributes;
    s.logical = _logical;
    s.anchorPositionOffset = _anchorPositionOffset;
    return s;
}
- (BOOL)isEqual:(id)o {
    NSTextSelection *s = o;
    return s == self || ([s isKindOfClass:[NSTextSelection class]] && [s.textRanges isEqual:_textRanges] && s.affinity == _affinity && s.granularity == _granularity);
}
- (NSUInteger)hash { return [_textRanges.firstObject hash]; }
@end

/* the word, sentence or paragraph ranges of a string, in order */
static void Units(NSString *s, NSStringEnumerationOptions by, void (^block)(NSRange content, NSRange whole)) {
    [s enumerateSubstringsInRange:NSMakeRange(0, s.length) options:by | NSStringEnumerationSubstringNotRequired
                       usingBlock:^(NSString *sub, NSRange content, NSRange whole, BOOL *stop) { block(content, whole); }];
}

@implementation NSTextSelectionNavigation
- (instancetype)initWithDataSource:(id)dataSource {
    if ((self = [super init])) { _textSelectionDataSource = dataSource; _allowsNonContiguousRanges = YES; }
    return self;
}
- (void)flushLayoutCache {}

- (NSUInteger)from:(NSUInteger)at forward:(BOOL)forward destination:(NSTextSelectionNavigationDestination)destination {
    NSTextLayoutManager *m = _textSelectionDataSource;
    NSString *s = [m uifString];
    NSUInteger length = s.length;
    __block NSUInteger found = forward ? length : 0;
    __block BOOL done = NO;
    switch (destination) {
    case NSTextSelectionNavigationDestinationCharacter:
        if (forward) return at < length ? NSMaxRange([s rangeOfComposedCharacterSequenceAtIndex:at]) : length;
        return at ? [s rangeOfComposedCharacterSequenceAtIndex:at - 1].location : 0;
    case NSTextSelectionNavigationDestinationWord:
    case NSTextSelectionNavigationDestinationSentence: {
        BOOL word = destination == NSTextSelectionNavigationDestinationWord;
        Units(s, word ? NSStringEnumerationByWords : NSStringEnumerationBySentences, ^(NSRange content, NSRange whole) {
            NSRange r = word ? content : whole;
            if (forward) { if (!done && NSMaxRange(r) > at) { found = NSMaxRange(r); done = YES; } }
            else if (r.location < at) found = r.location;
        });
        return found;
    }
    case NSTextSelectionNavigationDestinationLine: {
        NSUInteger end = 0;
        NSRange line = [m uifLineRangeAt:forward ? at : at ? at - 1 : 0 contentsEnd:&end];
        /* already at its end: the end of the next line */
        if (forward && at == end && at < length) [m uifLineRangeAt:NSMaxRange(line) contentsEnd:&end];
        return forward ? MAX(end, at) : line.location;
    }
    case NSTextSelectionNavigationDestinationParagraph:
        Units(s, NSStringEnumerationByParagraphs, ^(NSRange content, NSRange whole) {
            if (forward) { if (!done && NSMaxRange(content) >= at && (NSMaxRange(content) > at || NSMaxRange(whole) == length)) { found = NSMaxRange(content); done = YES; } }
            else if (content.location < at) found = content.location;
        });
        return found;
    default:
        return found;
    }
}

- (NSTextSelection *)destinationSelectionForTextSelection:(NSTextSelection *)selection direction:(NSTextSelectionNavigationDirection)direction
    destination:(NSTextSelectionNavigationDestination)destination extending:(BOOL)extending confined:(BOOL)confined {
    NSTextRange *range = selection.textRanges.firstObject;
    if (!range) return nil;
    /* confined: every location is the boundary of a character, so a move by character stays where it is, except away from
     * either end of the text */
    NSUInteger where = IndexOf(range.location), total = [(NSTextLayoutManager *)_textSelectionDataSource uifString].length;
    BOOL ahead = direction == NSTextSelectionNavigationDirectionForward || direction == NSTextSelectionNavigationDirectionRight;
    if (confined && !extending && destination == NSTextSelectionNavigationDestinationCharacter && direction < NSTextSelectionNavigationDirectionUp &&
        !(ahead ? where == 0 : where == total))
        return [[NSTextSelection alloc] initWithRange:[[NSTextRange alloc] initWithLocation:range.location] affinity:NSTextSelectionAffinityDownstream
                                          granularity:NSTextSelectionGranularityCharacter];
    BOOL forward = direction == NSTextSelectionNavigationDirectionForward || direction == NSTextSelectionNavigationDirectionRight || direction == NSTextSelectionNavigationDirectionDown;
    NSUInteger a = IndexOf(range.location), b = IndexOf(range.endLocation), to, at;
    BOOL vertical = direction >= NSTextSelectionNavigationDirectionUp;
    /* an extended selection moves the end that is not its anchor; one that was not extended here is anchored at its start */
    NSUInteger anchor = selection.uifAnchor ? selection.uifAnchor.unsignedIntegerValue : a;
    if (extending) at = anchor == b && a != b ? a : b;
    else at = !forward || (vertical && destination == NSTextSelectionNavigationDestinationCharacter) ? a : b;
    /* up and down: the column is the caret's, or the one kept from the move that ran off the first or last line */
    CGFloat column = selection.anchorPositionOffset;
    BOOL upstream = forward && destination == NSTextSelectionNavigationDestinationLine;
    if (vertical && destination == NSTextSelectionNavigationDestinationCharacter) {
        NSTextLayoutManager *m = _textSelectionDataSource;
        NSUInteger length = [m uifString].length, end = 0, edge = forward ? length : 0;
        CGFloat x = column > 0 ? column : [m uifXOfCharacter:at];
        to = [m uifIndexByMovingFrom:at lines:forward ? 1 : -1 x:x];
        NSRange line = [m uifLineRangeAt:to contentsEnd:&end];
        upstream = to == end && to != line.location && to != at;
        if (to == edge && to != at && [m uifLineRangeAt:at contentsEnd:NULL].location == [m uifLineRangeAt:edge contentsEnd:NULL].location)
            column = [m uifXOfCharacter:edge];      /* there was no line to go to */
    } else {
        column = 0;
        if (!extending && a != b && destination == NSTextSelectionNavigationDestinationCharacter)
            to = at;        /* a move collapses a selection to its end */
        else
            to = [self from:at forward:forward destination:destination];
        upstream = upstream && to != at;
    }
    NSTextRange *result = !extending ? Span(to, to)
        : destination >= NSTextSelectionNavigationDestinationLine ? Span(MIN(a, to), MAX(b, to))        /* a line and more: all stays selected */
        : Span(MIN(anchor, to), MAX(anchor, to));
    NSTextSelection *moved = [[NSTextSelection alloc] initWithRange:result affinity:upstream ? NSTextSelectionAffinityUpstream : NSTextSelectionAffinityDownstream
                                                        granularity:NSTextSelectionGranularityCharacter];
    /* extending up into the start of the text: the selection is anchored at that start afterwards */
    BOOL ranOff = vertical && destination == NSTextSelectionNavigationDestinationCharacter && !forward && to == 0;
    if (extending && !ranOff) moved.uifAnchor = @(anchor);
    moved.anchorPositionOffset = extending ? 0 : column;
    return moved;
}

- (NSTextSelection *)textSelectionForSelectionGranularity:(NSTextSelectionGranularity)granularity enclosingTextSelection:(NSTextSelection *)selection {
    NSString *s = [(NSTextLayoutManager *)_textSelectionDataSource uifString];
    NSTextRange *range = selection.textRanges.firstObject;
    NSUInteger a = IndexOf(range.location), b = IndexOf(range.endLocation);
    __block NSRange found = NSMakeRange(a, b - a);
    switch (granularity) {
    case NSTextSelectionGranularityCharacter:
        if (a < s.length) found = [s rangeOfComposedCharacterSequencesForRange:NSMakeRange(a, MAX(b - a, 1))];
        break;
    case NSTextSelectionGranularityWord: {
        __block BOOL word = NO;
        Units(s, NSStringEnumerationByWords, ^(NSRange content, NSRange whole) {
            if (NSLocationInRange(a, content)) { found = content; word = YES; }
        });
        if (!word && a < s.length) found = [s rangeOfComposedCharacterSequenceAtIndex:a];    /* between words: the character there */
        break;
    }
    case NSTextSelectionGranularitySentence:
        Units(s, NSStringEnumerationBySentences, ^(NSRange content, NSRange whole) {
            if (NSLocationInRange(a, whole)) found = whole;
        });
        break;
    case NSTextSelectionGranularityLine: {
        /* a line that wraps has no line range on macOS; one that ends in a newline (or ends the text) has */
        NSUInteger end = 0;
        NSRange line = [(NSTextLayoutManager *)_textSelectionDataSource uifLineRangeAt:a contentsEnd:&end];
        if (!(a < s.length && (end < NSMaxRange(line) || NSMaxRange(line) == s.length))) return selection;
        found = line;
        break;
    }
    case NSTextSelectionGranularityParagraph:
        if (a < s.length) found = [s paragraphRangeForRange:NSMakeRange(a, b - a)];
        break;
    default:
        return selection;
    }
    return [[NSTextSelection alloc] initWithRange:Span(found.location, NSMaxRange(found)) affinity:NSTextSelectionAffinityDownstream granularity:granularity];
}

- (NSArray<NSTextSelection *> *)textSelectionsInteractingAtPoint:(CGPoint)point inContainerAtLocation:(id<NSTextLocation>)containerLocation
    anchors:(NSArray<NSTextSelection *> *)anchors modifiers:(NSTextSelectionNavigationModifier)modifiers selecting:(BOOL)selecting bounds:(CGRect)bounds {
    NSTextLayoutManager *m = _textSelectionDataSource;
    NSTextSelectionAffinity affinity;
    NSUInteger at = [m uifIndexForPoint:point affinity:&affinity], from = at, to = at;
    NSTextRange *anchor = ((NSTextSelection *)anchors.firstObject).textRanges.firstObject;
    BOOL visual = (modifiers & NSTextSelectionNavigationModifierVisual) != 0;
    CGFloat offset = visual ? point.x : [m uifXOfCharacter:at];
    /* without a modifier the anchors are not used */
    if (anchor && (modifiers & (NSTextSelectionNavigationModifierExtend | NSTextSelectionNavigationModifierVisual))) {
        NSUInteger start = IndexOf(anchor.location);
        /* visual: a column selection, which stays on the anchor's line */
        NSUInteger end = visual ? [m uifIndexFrom:start atX:point.x] : at;
        from = MIN(start, end); to = MAX(start, end);
        affinity = !visual && end < start ? NSTextSelectionAffinityUpstream : NSTextSelectionAffinityDownstream;
        if (from != to) offset = [m uifXOfCharacter:start];
    }
    NSTextSelection *found = [[NSTextSelection alloc] initWithRange:Span(from, to) affinity:affinity granularity:NSTextSelectionGranularityCharacter];
    found.anchorPositionOffset = offset;
    found.transient = selecting;
    return @[ found ];
}
@end
