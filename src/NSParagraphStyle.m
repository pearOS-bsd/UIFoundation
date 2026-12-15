/* NSParagraphStyle.m -- our NSParagraphStyle and NSMutableParagraphStyle (UIFoundation), BSD-2-Clause.
 * What it does is what the probe in test/paragraphstyle_probe.m sees in Apple's classes on macOS 26:
 *  - a new style is natural aligned, word wrapping, natural direction, allows tightening, and has 12 left tab stops at 28, 56, ... 336 (also after setTabStops:nil);
 *  - the setters keep what they are given (no clamping), except the alignment (one byte), the line break mode (one byte) and the writing direction (anything but -1, 0, 1 becomes 0);
 *  - copy of an immutable style is the style; mutableCopy and setParagraphStyle: copy every field; setParagraphStyle:nil resets;
 *  - isEqual: compares the layout fields and the tab stops, not the tightening flag.
 */
#import "NSParagraphStyle.h"
#import "NSTextTab.h"

static NSArray *DefaultTabs(void)
{
    static NSArray *tabs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *a = [NSMutableArray array];
        for (int i = 1; i <= 12; i++) [a addObject:[[NSTextTab alloc] initWithType:NSLeftTabStopType location:28.0 * i]];
        tabs = [a copy];
    });
    return tabs;
}

static NSString *AlignmentName(NSTextAlignment a) { switch (a) { case NSTextAlignmentLeft: return @"Left"; case NSTextAlignmentCenter: return @"Center"; case NSTextAlignmentRight: return @"Right"; case NSTextAlignmentJustified: return @"Justified"; case NSTextAlignmentNatural: return @"Natural"; default: return [NSString stringWithFormat:@"%ld", (long)a]; } }
static NSString *BreakName(NSLineBreakMode m) { switch (m) { case NSLineBreakByWordWrapping: return @"WordWrapping"; case NSLineBreakByCharWrapping: return @"CharWrapping"; case NSLineBreakByClipping: return @"Clipping"; case NSLineBreakByTruncatingHead: return @"TruncatingHead"; case NSLineBreakByTruncatingTail: return @"TruncatingTail"; case NSLineBreakByTruncatingMiddle: return @"TruncatingMiddle"; default: return [NSString stringWithFormat:@"%ld", (long)m]; } }
static NSString *DirectionName(NSWritingDirection d) { return d == NSWritingDirectionNatural ? @"Natural" : d == NSWritingDirectionRightToLeft ? @"RightToLeft" : @"LeftToRight"; }

@interface NSParagraphStyle () {
@protected
    CGFloat _lineSpacing, _paragraphSpacing, _headIndent, _tailIndent, _firstLineHeadIndent, _minimumLineHeight, _maximumLineHeight, _lineHeightMultiple, _paragraphSpacingBefore, _defaultTabInterval;
    float _hyphenationFactor, _tighteningFactor;
    uint8_t _alignment, _lineBreakMode;
    NSInteger _direction, _headerLevel, _listIntentOrdinal;
    NSUInteger _lineBreakStrategy;
    BOOL _tightens, _usesDefaultHyphenation, _hangingPunctuation;
    NSArray *_tabs, *_lists, *_blocks;
    NSString *_codeHint;
}
- (void)_reset;
- (void)_copyFrom:(NSParagraphStyle *)o;
@end

@implementation NSParagraphStyle

+ (BOOL)supportsSecureCoding { return YES; }

+ (NSParagraphStyle *)defaultParagraphStyle
{
    static NSParagraphStyle *def;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ def = [[NSParagraphStyle alloc] init]; });
    return def;
}

+ (NSWritingDirection)defaultWritingDirectionForLanguage:(NSString *)lang
{
    if (!lang) return NSWritingDirectionLeftToRight;
    /* the languages written right to left (the language code is what comes before the first - or _); Foundation of a system without locale data answers left to right for all */
    static NSSet *rtl;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ rtl = [NSSet setWithObjects:@"ar", @"he", @"iw", @"fa", @"ur", @"yi", @"ps", @"sd", @"ug", @"dv", @"ckb", @"syr", @"ks", @"ku", @"azb", @"arc", @"nqo", @"pnb", @"ha", @"prs", nil]; });
    NSRange r = [lang rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]];
    NSString *code = [(r.location == NSNotFound ? lang : [lang substringToIndex:r.location]) lowercaseString];
    return [rtl containsObject:code] ? NSWritingDirectionRightToLeft : NSWritingDirectionLeftToRight;
}

- (void)_reset
{
    _lineSpacing = _paragraphSpacing = _headIndent = _tailIndent = _firstLineHeadIndent = _minimumLineHeight = _maximumLineHeight = _lineHeightMultiple = _paragraphSpacingBefore = _defaultTabInterval = 0;
    _hyphenationFactor = _tighteningFactor = 0; _alignment = NSTextAlignmentNatural; _lineBreakMode = NSLineBreakByWordWrapping;
    _direction = 0; _headerLevel = _listIntentOrdinal = 0; _lineBreakStrategy = 0; _tightens = _usesDefaultHyphenation = _hangingPunctuation = NO;
    _tabs = nil; _lists = _blocks = nil; _codeHint = nil;
}

- (instancetype)init
{
    self = [super init];
    if (self) { [self _reset]; _direction = NSWritingDirectionNatural; _tightens = YES; }
    return self;
}

- (void)_copyFrom:(NSParagraphStyle *)o
{
    _lineSpacing = o->_lineSpacing; _paragraphSpacing = o->_paragraphSpacing; _headIndent = o->_headIndent; _tailIndent = o->_tailIndent; _firstLineHeadIndent = o->_firstLineHeadIndent;
    _minimumLineHeight = o->_minimumLineHeight; _maximumLineHeight = o->_maximumLineHeight; _lineHeightMultiple = o->_lineHeightMultiple; _paragraphSpacingBefore = o->_paragraphSpacingBefore;
    _defaultTabInterval = o->_defaultTabInterval; _hyphenationFactor = o->_hyphenationFactor; _tighteningFactor = o->_tighteningFactor; _alignment = o->_alignment; _lineBreakMode = o->_lineBreakMode;
    _direction = o->_direction; _headerLevel = o->_headerLevel; _listIntentOrdinal = o->_listIntentOrdinal; _lineBreakStrategy = o->_lineBreakStrategy; _tightens = o->_tightens;
    _usesDefaultHyphenation = o->_usesDefaultHyphenation; _hangingPunctuation = o->_hangingPunctuation; _tabs = [o->_tabs copy]; _lists = [o->_lists copy]; _blocks = [o->_blocks copy]; _codeHint = [o->_codeHint copy];
}

- (CGFloat)lineSpacing { return _lineSpacing; }
- (CGFloat)paragraphSpacing { return _paragraphSpacing; }
- (NSTextAlignment)alignment { return (NSTextAlignment)_alignment; }
- (CGFloat)headIndent { return _headIndent; }
- (CGFloat)tailIndent { return _tailIndent; }
- (CGFloat)firstLineHeadIndent { return _firstLineHeadIndent; }
- (NSArray *)tabStops { return _tabs ?: DefaultTabs(); }
- (CGFloat)minimumLineHeight { return _minimumLineHeight; }
- (CGFloat)maximumLineHeight { return _maximumLineHeight; }
- (NSLineBreakMode)lineBreakMode { return (NSLineBreakMode)_lineBreakMode; }
- (NSWritingDirection)baseWritingDirection { return (NSWritingDirection)_direction; }
- (CGFloat)lineHeightMultiple { return _lineHeightMultiple; }
- (CGFloat)paragraphSpacingBefore { return _paragraphSpacingBefore; }
- (float)hyphenationFactor { return _hyphenationFactor; }
- (CGFloat)defaultTabInterval { return _defaultTabInterval; }
- (BOOL)allowsDefaultTighteningForTruncation { return _tightens; }
- (float)tighteningFactorForTruncation { return _tighteningFactor; }
- (NSLineBreakStrategy)lineBreakStrategy { return (NSLineBreakStrategy)_lineBreakStrategy; }
- (BOOL)usesDefaultHyphenation { return _usesDefaultHyphenation; }
- (NSInteger)headerLevel { return _headerLevel; }
- (NSArray *)textLists { return _lists ?: @[]; }
- (NSArray *)textBlocks { return _blocks ?: @[]; }
- (BOOL)allowsHangingPunctuation { return _hangingPunctuation; }
- (NSInteger)listIntentOrdinal { return _listIntentOrdinal; }
- (NSString *)codeBlockIntentLanguageHint { return _codeHint ?: @""; }

- (id)copyWithZone:(NSZone *)zone
{
    if ([self isMemberOfClass:[NSParagraphStyle class]]) return self;
    NSParagraphStyle *c = [[NSParagraphStyle alloc] init]; [c _copyFrom:self]; return c;
}

- (id)mutableCopyWithZone:(NSZone *)zone
{
    NSMutableParagraphStyle *c = [[NSMutableParagraphStyle alloc] init]; [c _copyFrom:self]; return c;
}

- (BOOL)isEqual:(id)object
{
    if (object == self) return YES;
    if (![object isKindOfClass:[NSParagraphStyle class]]) return NO;
    NSParagraphStyle *o = object;
    return _alignment == o->_alignment && _lineBreakMode == o->_lineBreakMode && _lineSpacing == o->_lineSpacing && _paragraphSpacing == o->_paragraphSpacing && _headIndent == o->_headIndent
        && _tailIndent == o->_tailIndent && _firstLineHeadIndent == o->_firstLineHeadIndent && _minimumLineHeight == o->_minimumLineHeight && _maximumLineHeight == o->_maximumLineHeight
        && _lineHeightMultiple == o->_lineHeightMultiple && _paragraphSpacingBefore == o->_paragraphSpacingBefore && _defaultTabInterval == o->_defaultTabInterval
        && _hyphenationFactor == o->_hyphenationFactor && _tightens == o->_tightens && _tighteningFactor == o->_tighteningFactor && _direction == o->_direction && _lineBreakStrategy == o->_lineBreakStrategy
        && _usesDefaultHyphenation == o->_usesDefaultHyphenation && _headerLevel == o->_headerLevel && _listIntentOrdinal == o->_listIntentOrdinal
        && [[self tabStops] isEqual:[o tabStops]] && [[self textLists] isEqual:[o textLists]] && [[self textBlocks] isEqual:[o textBlocks]];
}

- (NSUInteger)hash { return (NSUInteger)_alignment ^ ((NSUInteger)_lineBreakMode << 4) ^ (NSUInteger)(_lineSpacing * 16) ^ ((NSUInteger)(_headIndent * 16) << 8) ^ [[self tabStops] count]; }

- (NSString *)description
{
    return [NSString stringWithFormat:@"Alignment %@, LineSpacing %g, ParagraphSpacing %g, ParagraphSpacingBefore %g, HeadIndent %g, TailIndent %g, FirstLineHeadIndent %g, LineHeight %g/%g, LineHeightMultiple %g LineBreakMode %@, Tabs %@, DefaultTabInterval %g, Blocks %@, Lists %@, BaseWritingDirection %@, HyphenationFactor %g, TighteningForTruncation %@, HeaderLevel %ld LineBreakStrategy %lu PresentationIntents (\n) ListIntentOrdinal %ld CodeBlockIntentLanguageHint '%@'",
            AlignmentName(_alignment), _lineSpacing, _paragraphSpacing, _paragraphSpacingBefore, _headIndent, _tailIndent, _firstLineHeadIndent, _minimumLineHeight, _maximumLineHeight, _lineHeightMultiple,
            BreakName(_lineBreakMode), [self tabStops], _defaultTabInterval, [self textBlocks], [self textLists], DirectionName(_direction), _hyphenationFactor, _tightens ? @"YES" : @"NO",
            (long)_headerLevel, (unsigned long)_lineBreakStrategy, (long)_listIntentOrdinal, [self codeBlockIntentLanguageHint]];
}

/* coding: the keys of Apple's archive; zero values are left out; the alignment is archived with the old numbers (right 1, center 2), the writing direction plus one */
- (void)encodeWithCoder:(NSCoder *)c
{
    NSInteger al = _alignment == NSTextAlignmentRight ? 1 : _alignment == NSTextAlignmentCenter ? 2 : _alignment;
    if (al) [c encodeInteger:al forKey:@"NSAlignment"];
    if (_tightens) [c encodeBool:YES forKey:@"NSAllowsTighteningForTruncation"];
    if (_defaultTabInterval) [c encodeDouble:_defaultTabInterval forKey:@"NSDefaultTabInterval"];
    if (_firstLineHeadIndent) [c encodeDouble:_firstLineHeadIndent forKey:@"NSFirstLineHeadIndent"];
    if (_headIndent) [c encodeDouble:_headIndent forKey:@"NSHeadIndent"];
    if (_hyphenationFactor) [c encodeFloat:_hyphenationFactor forKey:@"NSHyphenationFactor"];
    if (_lineBreakMode) [c encodeInteger:_lineBreakMode forKey:@"NSLineBreakMode"];
    if (_lineHeightMultiple) [c encodeDouble:_lineHeightMultiple forKey:@"NSLineHeightMultiple"];
    if (_maximumLineHeight) [c encodeDouble:_maximumLineHeight forKey:@"NSMaxLineHeight"];
    if (_minimumLineHeight) [c encodeDouble:_minimumLineHeight forKey:@"NSMinLineHeight"];
    if (_paragraphSpacing) [c encodeDouble:_paragraphSpacing forKey:@"NSParagraphSpacing"];
    if (_paragraphSpacingBefore) [c encodeDouble:_paragraphSpacingBefore forKey:@"NSParagraphSpacingBefore"];
    if (_tailIndent) [c encodeDouble:_tailIndent forKey:@"NSTailIndent"];
    [c encodeObject:_tabs forKey:@"NSTabStops"];   /* nil (the default tabs) is archived as null */
    if (_direction + 1) [c encodeInteger:_direction + 1 forKey:@"NSWritingDirection"];
    if (_lineBreakStrategy) [c encodeInteger:_lineBreakStrategy forKey:@"NSLineBreakStrategy"];
    if (_tighteningFactor) [c encodeFloat:_tighteningFactor forKey:@"NSTighteningFactorForTruncation"];
    if (_usesDefaultHyphenation) [c encodeBool:YES forKey:@"NSUsesDefaultHyphenation"];
}

- (instancetype)initWithCoder:(NSCoder *)c
{
    self = [self init];
    if (!self) return nil;
    NSInteger al = [c containsValueForKey:@"NSAlignment"] ? [c decodeIntegerForKey:@"NSAlignment"] : 0;
    _alignment = al == 1 ? NSTextAlignmentRight : al == 2 ? NSTextAlignmentCenter : al;
    _tightens = [c decodeBoolForKey:@"NSAllowsTighteningForTruncation"];
    _defaultTabInterval = [c decodeDoubleForKey:@"NSDefaultTabInterval"]; _firstLineHeadIndent = [c decodeDoubleForKey:@"NSFirstLineHeadIndent"]; _headIndent = [c decodeDoubleForKey:@"NSHeadIndent"];
    _hyphenationFactor = [c decodeFloatForKey:@"NSHyphenationFactor"]; _lineBreakMode = (uint8_t)[c decodeIntegerForKey:@"NSLineBreakMode"]; _lineHeightMultiple = [c decodeDoubleForKey:@"NSLineHeightMultiple"];
    _maximumLineHeight = [c decodeDoubleForKey:@"NSMaxLineHeight"]; _minimumLineHeight = [c decodeDoubleForKey:@"NSMinLineHeight"]; _paragraphSpacing = [c decodeDoubleForKey:@"NSParagraphSpacing"];
    _paragraphSpacingBefore = [c decodeDoubleForKey:@"NSParagraphSpacingBefore"]; _tailIndent = [c decodeDoubleForKey:@"NSTailIndent"];
    _tabs = [c decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NSTextTab class], nil] forKey:@"NSTabStops"];
    _direction = [c decodeIntegerForKey:@"NSWritingDirection"] - 1; if (_direction < -1 || _direction > 1) _direction = 0;
    _lineBreakStrategy = [c decodeIntegerForKey:@"NSLineBreakStrategy"]; _tighteningFactor = [c decodeFloatForKey:@"NSTighteningFactorForTruncation"]; _usesDefaultHyphenation = [c decodeBoolForKey:@"NSUsesDefaultHyphenation"];
    return self;
}
@end

@implementation NSMutableParagraphStyle

@dynamic lineSpacing, paragraphSpacing, alignment, headIndent, tailIndent, firstLineHeadIndent, tabStops, minimumLineHeight, maximumLineHeight, lineBreakMode, baseWritingDirection, lineHeightMultiple,
    paragraphSpacingBefore, hyphenationFactor, defaultTabInterval, allowsDefaultTighteningForTruncation, tighteningFactorForTruncation, lineBreakStrategy, usesDefaultHyphenation, headerLevel,
    textLists, textBlocks, allowsHangingPunctuation, listIntentOrdinal, codeBlockIntentLanguageHint;

#define SET(name, Name, type, field) - (void)set##Name:(type)v { field = v; }
SET(lineSpacing, LineSpacing, CGFloat, _lineSpacing)
SET(paragraphSpacing, ParagraphSpacing, CGFloat, _paragraphSpacing)
SET(headIndent, HeadIndent, CGFloat, _headIndent)
SET(tailIndent, TailIndent, CGFloat, _tailIndent)
SET(firstLineHeadIndent, FirstLineHeadIndent, CGFloat, _firstLineHeadIndent)
SET(minimumLineHeight, MinimumLineHeight, CGFloat, _minimumLineHeight)
SET(maximumLineHeight, MaximumLineHeight, CGFloat, _maximumLineHeight)
SET(lineHeightMultiple, LineHeightMultiple, CGFloat, _lineHeightMultiple)
SET(paragraphSpacingBefore, ParagraphSpacingBefore, CGFloat, _paragraphSpacingBefore)
SET(defaultTabInterval, DefaultTabInterval, CGFloat, _defaultTabInterval)
SET(hyphenationFactor, HyphenationFactor, float, _hyphenationFactor)
SET(allowsDefaultTighteningForTruncation, AllowsDefaultTighteningForTruncation, BOOL, _tightens)
SET(tighteningFactorForTruncation, TighteningFactorForTruncation, float, _tighteningFactor)
SET(usesDefaultHyphenation, UsesDefaultHyphenation, BOOL, _usesDefaultHyphenation)
SET(headerLevel, HeaderLevel, NSInteger, _headerLevel)
SET(allowsHangingPunctuation, AllowsHangingPunctuation, BOOL, _hangingPunctuation)
SET(listIntentOrdinal, ListIntentOrdinal, NSInteger, _listIntentOrdinal)

- (void)setAlignment:(NSTextAlignment)v { _alignment = (uint8_t)v; }
- (void)setLineBreakMode:(NSLineBreakMode)v { _lineBreakMode = (uint8_t)v; }
- (void)setBaseWritingDirection:(NSWritingDirection)v { _direction = (v == NSWritingDirectionNatural || v == NSWritingDirectionLeftToRight || v == NSWritingDirectionRightToLeft) ? v : 0; }
- (void)setLineBreakStrategy:(NSLineBreakStrategy)v { _lineBreakStrategy = (NSUInteger)v; }
- (void)setTabStops:(NSArray *)v { _tabs = v ? [v copy] : nil; }
- (void)setTextLists:(NSArray *)v { _lists = [v copy]; }
- (void)setTextBlocks:(NSArray *)v { _blocks = [v copy]; }
- (void)setCodeBlockIntentLanguageHint:(NSString *)v { _codeHint = [v copy]; }

- (void)addTabStop:(NSTextTab *)t
{
    NSMutableArray *a = [[self tabStops] mutableCopy]; NSUInteger i = 0;
    while (i < a.count && [a[i] location] <= t.location) i++;
    [a insertObject:t atIndex:i]; _tabs = [a copy];
}

- (void)removeTabStop:(NSTextTab *)t
{
    NSMutableArray *a = [[self tabStops] mutableCopy]; NSUInteger i = [a indexOfObject:t];
    if (i != NSNotFound) { [a removeObjectAtIndex:i]; _tabs = [a copy]; }
}

- (void)setParagraphStyle:(NSParagraphStyle *)o { if (o) [self _copyFrom:o]; else [self _reset]; }
@end
