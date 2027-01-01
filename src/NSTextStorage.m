/* NSTextStorage.m -- our NSTextStorage (UIFoundation), BSD-2-Clause.
 *
 * What it does is taken from the observed behaviour of Apple's class (test/textstorage_probe.m, run against Apple's and against this file on a macOS runner; results in
 * docs/development/APPLE-DECISIONS.md "NSTextStorage"):
 *  - +alloc on NSTextStorage returns an NSConcreteTextStorage (class names, superclass chain, copy classes are visible to programs);
 *  - the edit state is kept as a start, an end in the coordinates after the edit, and the accumulated change in length; edited:range:changeInLength: takes the range of the
 *    characters that were replaced (the old range), the reported editedRange is {start, end - start};
 *  - outside beginEditing/endEditing every edit runs processEditing at once; processEditing posts the will notification, calls the delegate, fixes attributes, tells the layout
 *    managers, posts the did notification, calls the delegate, then clears the state (the location of editedRange becomes NSNotFound, its length stays).
 */
#import "NSTextStorage.h"
#import <objc/runtime.h>
#import <objc/message.h>

NSNotificationName const NSTextStorageWillProcessEditingNotification = @"NSTextStorageWillProcessEditingNotification";
NSNotificationName const NSTextStorageDidProcessEditingNotification = @"NSTextStorageDidProcessEditingNotification";

@interface NSConcreteTextStorage : NSTextStorage
@end

@implementation NSTextStorage {
    NSUInteger _eStart, _eEnd, _eLength;   /* the edit in progress: start, end after the edit; _eLength is what editedRange.length keeps after processEditing */
    BOOL _eValid;
    NSInteger _delta;
    NSTextStorageEditActions _mask;
    NSInteger _editCount;
    NSMutableArray *_layoutManagers;
    __weak id<NSTextStorageDelegate> _delegate;
    __weak id<NSTextStorageObserving> _observer;
    BOOL _processing;
    BOOL _fixing;
    BOOL _ensuresFixing, _ensuresFixingFont;
}

- (BOOL)ensuresFixingAttributes { return _ensuresFixing; }
- (void)setEnsuresFixingAttributes:(BOOL)f { _ensuresFixing = f; }
- (BOOL)ensuresFixingFontAttributes { return _ensuresFixingFont; }
- (void)setEnsuresFixingFontAttributes:(BOOL)f { _ensuresFixingFont = f; }
- (void)_setInitialEditedLength:(NSUInteger)n { _eLength = n; }
- (BOOL)_attributeFixingInProgress { return _fixing; }
- (void)_setAttributeFixingInProgress:(BOOL)f { _fixing = f; }

+ (BOOL)supportsSecureCoding { return YES; }
- (Class)classForCoder { return [NSTextStorage class]; }

+ (instancetype)allocWithZone:(NSZone *)zone
{
    if (self == [NSTextStorage class]) return [NSConcreteTextStorage allocWithZone:zone];
    return [super allocWithZone:zone];
}

- (instancetype)init { self = [super init]; if (self) { _ensuresFixing = YES; _ensuresFixingFont = NO; } return self; }

- (id<NSTextStorageDelegate>)delegate { return _delegate; }
- (void)setDelegate:(id<NSTextStorageDelegate>)d { _delegate = d; }
- (id<NSTextStorageObserving>)textStorageObserver { return _observer; }
- (void)setTextStorageObserver:(id<NSTextStorageObserving>)o { _observer = o; }
- (BOOL)fixesAttributesLazily { return YES; }
- (NSTextStorageEditActions)editedMask { return _mask; }
- (NSInteger)changeInLength { return _delta; }
- (NSRange)editedRange { return NSMakeRange(_eValid ? _eStart : NSNotFound, _eValid ? _eEnd - _eStart : _eLength); }
- (NSArray *)layoutManagers { return _layoutManagers ? [_layoutManagers copy] : @[]; }

- (void)addLayoutManager:(NSLayoutManager *)lm
{
    if (!_layoutManagers) _layoutManagers = [NSMutableArray array];
    [_layoutManagers addObject:lm];   /* Apple's does not look for a duplicate */
    if ([(id)lm respondsToSelector:@selector(setTextStorage:)]) [(id)lm setTextStorage:self];
}

- (void)removeLayoutManager:(NSLayoutManager *)lm
{
    NSUInteger i = [_layoutManagers indexOfObjectIdenticalTo:lm];
    if (i == NSNotFound) return;
    [_layoutManagers removeObjectAtIndex:i];
    if ([(id)lm respondsToSelector:@selector(setTextStorage:)]) [(id)lm setTextStorage:nil];
}

- (void)beginEditing { _editCount++; }

- (void)endEditing
{
    if (_editCount <= 0) return;
    if (--_editCount == 0) [self processEditing];
}

- (void)edited:(NSTextStorageEditActions)mask range:(NSRange)r changeInLength:(NSInteger)delta
{
    _mask |= mask;
    if (!_eValid) { _eStart = r.location; _eEnd = r.location + r.length + delta; _delta = delta; _eValid = YES; }
    else {
        NSUInteger end = r.location + r.length; if (_eEnd > end) end = _eEnd;
        if (r.location < _eStart) _eStart = r.location;
        _eEnd = end + delta; _delta += delta;
    }
    if (_editCount == 0 && !_processing) [self processEditing];
}

- (void)invalidateAttributesInRange:(NSRange)r { /* attributes are fixed when edited (see processEditing) */ }

- (void)ensureAttributesAreFixedInRange:(NSRange)r { [self fixAttributesInRange:r]; }

/* the font of Apple's default text attributes: Helvetica 12 */
static id DefaultFont(void)
{
    static id def;
    if (def) return def;
    Class font = NSClassFromString(@"NSFont");
    if (!font) return nil;
    return def = ((id (*)(id, SEL, id, CGFloat))objc_msgSend)((id)font, NSSelectorFromString(@"fontWithName:size:"), @"Helvetica", 12.0);
}

- (void)fixFontAttributeInRange:(NSRange)r
{
    id def = DefaultFont();
    if (!def || _fixing) return;
    _fixing = YES;
    NSUInteger i = r.location, end = NSMaxRange(r);
    while (i < end) {
        NSRange run; id f = [self attribute:@"NSFont" atIndex:i longestEffectiveRange:&run inRange:NSMakeRange(i, end - i)];
        if (!f && def) [self _addAttributeWithoutEditing:@"NSFont" value:def range:run];
        i = NSMaxRange(run);
    }
    _fixing = NO;
}

- (void)_addAttributeWithoutEditing:(NSString *)n value:(id)v range:(NSRange)r { [self addAttribute:n value:v range:r]; }   /* a subclass with its own storage: through its primitives */

- (void)fixAttributesInRange:(NSRange)r { if (r.length) [self fixFontAttributeInRange:r]; }

- (void)processEditing
{
    _processing = YES;
    NSRange er = [self editedRange]; NSTextStorageEditActions m = _mask; NSInteger d = _delta;
    NSDictionary *none = nil;
    (void)none;
    [[NSNotificationCenter defaultCenter] postNotificationName:NSTextStorageWillProcessEditingNotification object:self];
    id<NSTextStorageDelegate> dg = _delegate;
    if ([dg respondsToSelector:@selector(textStorage:willProcessEditing:range:changeInLength:)]) [dg textStorage:self willProcessEditing:_mask range:[self editedRange] changeInLength:_delta];
    er = [self editedRange]; m = _mask; d = _delta;
    NSRange fix = er; if (fix.location != NSNotFound) { NSUInteger len = [self length]; if (fix.location > len) fix.length = 0, fix.location = len; else if (NSMaxRange(fix) > len) fix.length = len - fix.location; [self fixAttributesInRange:fix]; }
    for (id lm in [[_layoutManagers copy] reverseObjectEnumerator]) {   /* the last one added is told first */
        if ([lm respondsToSelector:@selector(processEditingForTextStorage:edited:range:changeInLength:invalidatedRange:)])
            [(id<NSTextStorageObserving>)lm processEditingForTextStorage:self edited:m range:er changeInLength:d invalidatedRange:er];
    }
    [_observer processEditingForTextStorage:self edited:m range:er changeInLength:d invalidatedRange:er];
    [[NSNotificationCenter defaultCenter] postNotificationName:NSTextStorageDidProcessEditingNotification object:self];
    if ([dg respondsToSelector:@selector(textStorage:didProcessEditing:range:changeInLength:)]) [dg textStorage:self didProcessEditing:_mask range:[self editedRange] changeInLength:_delta];
    _eLength = _eValid ? _eEnd - _eStart : _eLength; _eValid = NO; _mask = 0; _delta = 0;
    _processing = NO;
}

/* coding: Apple's keys are those of NSAttributedString (NSString, NSAttributes, NSAttributeInfo) and NSDelegate; the archived class is NSTextStorage */
- (void)encodeWithCoder:(NSCoder *)c
{
    [[[NSMutableAttributedString alloc] initWithAttributedString:self] encodeWithCoder:c];
    [c encodeConditionalObject:_delegate forKey:@"NSDelegate"];
}

- (instancetype)initWithCoder:(NSCoder *)c
{
    NSMutableAttributedString *m = [[NSMutableAttributedString alloc] initWithCoder:c];
    self = [self initWithAttributedString:m];
    if (self) _delegate = [c decodeObjectForKey:@"NSDelegate"];
    return self;
}

@end

@implementation NSConcreteTextStorage {
    NSMutableAttributedString *_contents;
}

- (instancetype)initWithString:(NSString *)s attributes:(NSDictionary *)a
{
    self = [super init];
    if (self) { _contents = [[NSMutableAttributedString alloc] initWithString:s ?: @"" attributes:a]; [self _setInitialEditedLength:[_contents length]]; }
    return self;
}
- (instancetype)initWithString:(NSString *)s { return [self initWithString:s attributes:nil]; }
- (instancetype)initWithAttributedString:(NSAttributedString *)s
{
    self = [super init];
    if (self) { _contents = [s mutableCopy] ?: [[NSMutableAttributedString alloc] init]; [self _setInitialEditedLength:[_contents length]]; }
    return self;
}
- (instancetype)init { return [self initWithString:@"" attributes:nil]; }

- (NSString *)string { return [_contents string]; }
- (NSUInteger)length { return [_contents length]; }
- (void)_addAttributeWithoutEditing:(NSString *)n value:(id)v range:(NSRange)r { [_contents addAttribute:n value:v range:r]; }

/* attributes are fixed when they are read (fixesAttributesLazily) */
- (NSDictionary *)attributesAtIndex:(NSUInteger)i effectiveRange:(NSRange *)r
{
    NSRange all = NSMakeRange(0, [_contents length]), run;
    NSDictionary *a = [_contents attributesAtIndex:i longestEffectiveRange:&run inRange:all];   /* Apple's answers with the longest run */
    if (!a[@"NSFont"] && ![self _attributeFixingInProgress] && DefaultFont()) { [self fixFontAttributeInRange:run]; a = [_contents attributesAtIndex:i longestEffectiveRange:&run inRange:all]; }
    if (r) *r = run;
    return a;
}
- (NSDictionary *)attributesAtIndex:(NSUInteger)i longestEffectiveRange:(NSRange *)r inRange:(NSRange)lim
{
    if (![self _attributeFixingInProgress]) [self fixFontAttributeInRange:lim];
    return [_contents attributesAtIndex:i longestEffectiveRange:r inRange:lim];
}
- (id)attribute:(NSAttributedStringKey)n atIndex:(NSUInteger)i effectiveRange:(NSRange *)r { return [[self attributesAtIndex:i effectiveRange:r] objectForKey:n]; }
- (id)attribute:(NSAttributedStringKey)n atIndex:(NSUInteger)i longestEffectiveRange:(NSRange *)r inRange:(NSRange)lim
{
    if (![self _attributeFixingInProgress]) [self fixFontAttributeInRange:lim];
    return [_contents attribute:n atIndex:i longestEffectiveRange:r inRange:lim];
}

- (void)replaceCharactersInRange:(NSRange)r withString:(NSString *)s
{
    NSUInteger old = [_contents length];
    [_contents replaceCharactersInRange:r withString:s];
    [self edited:NSTextStorageEditedCharacters range:r changeInLength:(NSInteger)[_contents length] - (NSInteger)old];
}
- (void)replaceCharactersInRange:(NSRange)r withAttributedString:(NSAttributedString *)s
{
    NSUInteger old = [_contents length];
    [_contents replaceCharactersInRange:r withAttributedString:s];
    [self edited:NSTextStorageEditedCharacters | NSTextStorageEditedAttributes range:r changeInLength:(NSInteger)[_contents length] - (NSInteger)old];
}
- (void)setAttributes:(NSDictionary *)a range:(NSRange)r
{
    [_contents setAttributes:a range:r];
    if (r.length) [self edited:NSTextStorageEditedAttributes range:r changeInLength:0];
}
- (void)addAttribute:(NSAttributedStringKey)n value:(id)v range:(NSRange)r
{
    [_contents addAttribute:n value:v range:r];
    if (r.length) [self edited:NSTextStorageEditedAttributes range:r changeInLength:0];
}
- (void)addAttributes:(NSDictionary *)a range:(NSRange)r
{
    [_contents addAttributes:a range:r];
    if (r.length) [self edited:NSTextStorageEditedAttributes range:r changeInLength:0];
}
- (void)removeAttribute:(NSAttributedStringKey)n range:(NSRange)r
{
    [_contents removeAttribute:n range:r];
    if (r.length) [self edited:NSTextStorageEditedAttributes range:r changeInLength:0];
}

- (Class)classForCoder { return [NSTextStorage class]; }

@end
