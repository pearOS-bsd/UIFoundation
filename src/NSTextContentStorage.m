/* NSTextElement, NSTextParagraph, NSTextContentManager and NSTextContentStorage: one element for each paragraph of a text storage.
 * BSD-2-Clause, compiled with ARC.  Behaviour: test/textkit2_probe.m on macOS 26.7.2. */
#import "NSTextKit2.h"

@interface NSTextLayoutManager (UIFContent)
- (void)uifSetContentManager:(nullable NSTextContentManager *)manager;
- (void)uifInvalidate;
- (void)uifInvalidateKeepingWidth:(BOOL)keep;
- (void)uifEdited:(NSRange)range changeInLength:(NSInteger)delta;
@end

@interface NSObject (UIFContentDelegate)
- (NSTextParagraph *)textContentStorage:(NSTextContentStorage *)storage textParagraphWithRange:(NSRange)range;
- (BOOL)textContentManager:(NSTextContentManager *)manager shouldEnumerateTextElement:(NSTextElement *)element options:(NSTextContentManagerEnumerationOptions)options;
@end

@implementation NSTextElement {
    NSMutableArray *_children;
}
- (instancetype)initWithTextContentManager:(NSTextContentManager *)manager {
    if ((self = [super init])) _textContentManager = manager;
    return self;
}
- (instancetype)init { return [self initWithTextContentManager:nil]; }
- (NSArray *)childElements { return _children ? [_children copy] : @[]; }
- (BOOL)isRepresentedElement { return YES; }
@end

@interface NSTextParagraph ()
@property (readwrite, strong) NSTextRange *paragraphContentRange, *paragraphSeparatorRange;
@end

@implementation NSTextParagraph
- (instancetype)initWithAttributedString:(NSAttributedString *)string {
    if ((self = [super initWithTextContentManager:nil])) _attributedString = string ?: [[NSAttributedString alloc] initWithString:@""];
    return self;
}
- (instancetype)initWithTextContentManager:(NSTextContentManager *)manager {
    if ((self = [self initWithAttributedString:nil])) self.textContentManager = manager;
    return self;
}
- (instancetype)init { return [self initWithAttributedString:nil]; }
@end

@implementation NSTextContentManager {
    NSMutableArray<NSTextLayoutManager *> *_managers;
    NSInteger _transactions;
}
- (instancetype)init {
    if ((self = [super init])) { _managers = [NSMutableArray array]; _automaticallySynchronizesTextLayoutManagers = YES; }
    return self;
}
- (NSArray *)textLayoutManagers { return [_managers copy]; }
- (void)addTextLayoutManager:(NSTextLayoutManager *)manager {
    if ([_managers indexOfObjectIdenticalTo:manager] != NSNotFound) return;
    [_managers addObject:manager];
    [manager uifSetContentManager:self];
}
- (void)removeTextLayoutManager:(NSTextLayoutManager *)manager {
    if (_primaryTextLayoutManager == manager) _primaryTextLayoutManager = nil;
    [manager uifSetContentManager:nil];
    [_managers removeObjectIdenticalTo:manager];
}
- (void)synchronizeTextLayoutManagers:(void (^)(NSError *))completion {
    for (NSTextLayoutManager *m in _managers) [m uifInvalidate];
    if (completion) completion(nil);
}
- (BOOL)hasEditingTransaction { return _transactions > 0; }
- (void)performEditingTransactionUsingBlock:(void (NS_NOESCAPE ^)(void))transaction {
    _transactions++;
    @try { transaction(); }
    @finally { _transactions--; }
}
- (void)recordEditActionInRange:(NSTextRange *)original newTextRange:(NSTextRange *)changed { [self synchronizeTextLayoutManagers:nil]; }
- (NSTextRange *)documentRange { return nil; }
- (NSArray *)textElementsForRange:(NSTextRange *)range { return @[]; }
- (id<NSTextLocation>)locationFromLocation:(id<NSTextLocation>)location withOffset:(NSInteger)offset { return nil; }
- (NSInteger)offsetFromLocation:(id<NSTextLocation>)from toLocation:(id<NSTextLocation>)to { return NSNotFound; }
- (id<NSTextLocation>)enumerateTextElementsFromLocation:(id<NSTextLocation>)location options:(NSTextContentManagerEnumerationOptions)options
                                             usingBlock:(BOOL (NS_NOESCAPE ^)(NSTextElement *))block { return nil; }
@end

static NSInteger IndexOf(id<NSTextLocation> location) { return ((NSCountableTextLocation *)location).characterIndex; }
static NSTextRange *Span(NSUInteger a, NSUInteger b) {
    return [[NSTextRange alloc] initWithLocation:[[NSCountableTextLocation alloc] initWithIndex:a] endLocation:[[NSCountableTextLocation alloc] initWithIndex:b]];
}

@implementation NSTextContentStorage {
    NSTextStorage *_storage;
    NSAttributedString *_own;
    NSArray<NSTextParagraph *> *_elements, *_old;     /* the paragraphs before the last edit: the unchanged ones are kept */
    NSRange _edited;
    NSInteger _delta;
}
@synthesize textStorage = _storage;

- (instancetype)init {
    if ((self = [super init])) self.textStorage = [NSTextStorage new];
    return self;
}
- (void)setTextStorage:(NSTextStorage *)storage {
    if (_storage.textStorageObserver == self) _storage.textStorageObserver = nil;
    _storage = storage;
    storage.textStorageObserver = self;
    _own = nil;
    [self changed];
}
- (NSAttributedString *)attributedString { return _storage ?: _own; }
- (void)setAttributedString:(NSAttributedString *)string {
    self.textStorage = nil;
    _own = [string copy];
    [self changed];
}
- (void)changed {
    _elements = _old = nil;
    for (NSTextLayoutManager *m in self.textLayoutManagers) [m uifInvalidate];
}
- (void)addTextLayoutManager:(NSTextLayoutManager *)manager { [super addTextLayoutManager:manager]; }

- (void)processEditingForTextStorage:(NSTextStorage *)storage edited:(NSTextStorageEditActions)mask range:(NSRange)range changeInLength:(NSInteger)delta
                    invalidatedRange:(NSRange)invalidated {
    if (_elements) { _old = _elements; _edited = range; _delta = delta; }
    else _old = nil;        /* two edits without a look in between: all paragraphs are new */
    _elements = nil;
    for (NSTextLayoutManager *m in self.textLayoutManagers) {
        [m uifEdited:range changeInLength:delta];
        [m uifInvalidateKeepingWidth:range.length < storage.length];
    }
}
- (void)performEditingTransactionForTextStorage:(NSTextStorage *)storage usingBlock:(void (NS_NOESCAPE ^)(void))transaction {
    [self performEditingTransactionUsingBlock:transaction];
}

- (NSUInteger)length { return self.attributedString.length; }
- (NSTextRange *)documentRange { return Span(0, self.length); }
- (id<NSTextLocation>)locationFromLocation:(id<NSTextLocation>)location withOffset:(NSInteger)offset {
    NSInteger i = IndexOf(location) + offset;
    return i < 0 || i > (NSInteger)self.length ? nil : [[NSCountableTextLocation alloc] initWithIndex:i];
}
- (NSInteger)offsetFromLocation:(id<NSTextLocation>)from toLocation:(id<NSTextLocation>)to { return IndexOf(to) - IndexOf(from); }

- (NSArray<NSTextParagraph *> *)paragraphs {
    if (_elements) return _elements;
    NSAttributedString *text = self.attributedString;
    NSString *s = text.string;
    NSMutableArray *all = [NSMutableArray array];
    id delegate = self.delegate;
    NSMapTable *before = [NSMapTable strongToStrongObjectsMapTable];       /* new start -> the old paragraph */
    for (NSTextParagraph *old in _old) {
        NSUInteger a = IndexOf(old.elementRange.location), b = IndexOf(old.elementRange.endLocation);
        if (b <= _edited.location) [before setObject:old forKey:@(a)];
        else if ((NSInteger)a >= (NSInteger)NSMaxRange(_edited) - _delta) [before setObject:old forKey:@(a + _delta)];
    }
    for (NSUInteger at = 0; at < s.length; ) {
        NSUInteger end = 0, contents = 0;
        [s getParagraphStart:NULL end:&end contentsEnd:&contents forRange:NSMakeRange(at, 0)];
        NSTextParagraph *p = nil, *kept = [before objectForKey:@(at)];
        if (kept && [kept.attributedString isEqualToAttributedString:[text attributedSubstringFromRange:NSMakeRange(at, end - at)]]) p = kept;
        if (!p && [delegate respondsToSelector:@selector(textContentStorage:textParagraphWithRange:)])
            p = [delegate textContentStorage:self textParagraphWithRange:NSMakeRange(at, end - at)];
        if (!p) p = [[NSTextParagraph alloc] initWithAttributedString:[text attributedSubstringFromRange:NSMakeRange(at, end - at)]];
        p.textContentManager = self;
        p.elementRange = Span(at, end);
        p.paragraphContentRange = Span(at, contents);
        p.paragraphSeparatorRange = Span(contents, end);
        [all addObject:p];
        at = end;
    }
    _old = nil;
    return _elements = all;
}

/* the elements that begin in the range, and only for a range that begins with an element */
- (NSArray *)textElementsForRange:(NSTextRange *)range {
    NSInteger a = IndexOf(range.location), b = IndexOf(range.endLocation);
    NSMutableArray *found = [NSMutableArray array];
    BOOL started = NO;
    for (NSTextParagraph *p in self.paragraphs) {
        NSInteger start = IndexOf(p.elementRange.location);
        if (start == a) started = YES;
        if (started && start < b) [found addObject:p];
    }
    return found;
}

- (id<NSTextLocation>)enumerateTextElementsFromLocation:(id<NSTextLocation>)location options:(NSTextContentManagerEnumerationOptions)options
                                             usingBlock:(BOOL (NS_NOESCAPE ^)(NSTextElement *))block {
    BOOL reverse = (options & NSTextContentManagerEnumerationOptionsReverse) != 0;
    NSArray<NSTextParagraph *> *all = self.paragraphs;
    NSInteger at = location ? IndexOf(location) : reverse ? (NSInteger)self.length : 0;
    id delegate = self.delegate;
    id<NSTextLocation> last = nil;
    for (NSUInteger n = 0; n < all.count; n++) {
        NSTextParagraph *p = all[reverse ? all.count - 1 - n : n];
        if (reverse ? IndexOf(p.elementRange.location) >= at : IndexOf(p.elementRange.endLocation) <= at) continue;
        if ([delegate respondsToSelector:@selector(textContentManager:shouldEnumerateTextElement:options:)]
            && ![delegate textContentManager:self shouldEnumerateTextElement:p options:options]) continue;
        last = reverse ? p.elementRange.location : p.elementRange.endLocation;
        if (!block(p)) break;
    }
    return last;
}

- (NSAttributedString *)attributedStringForTextElement:(NSTextElement *)element {
    return [element isKindOfClass:[NSTextParagraph class]] ? ((NSTextParagraph *)element).attributedString : nil;
}
- (NSTextElement *)textElementForAttributedString:(NSAttributedString *)string { return [[NSTextParagraph alloc] initWithAttributedString:string]; }
- (NSTextRange *)adjustedTextRangeForTextRange:(NSTextRange *)range forEditingTextSelection:(BOOL)editing { return nil; }
@end

