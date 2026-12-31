/* NSParagraphStyle.h -- our NSParagraphStyle and NSMutableParagraphStyle (UIFoundation), BSD-2-Clause.
 * Interface from the class dump of UIFoundation (macOS 26); behaviour from test/paragraphstyle_probe.m run against Apple's classes.  The values of the enums are the ones of the current SDK. */
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSInteger, NSTextAlignment) {
    NSTextAlignmentLeft = 0,
#if __arm64__
    NSTextAlignmentCenter = 1,
    NSTextAlignmentRight = 2,
#else                               /* x86_64 macOS keeps AppKit's old values */
    NSTextAlignmentRight = 1,
    NSTextAlignmentCenter = 2,
#endif
    NSTextAlignmentJustified = 3,
    NSTextAlignmentNatural = 4
};

typedef NS_ENUM(NSInteger, NSWritingDirection) {
    NSWritingDirectionNatural = -1,
    NSWritingDirectionLeftToRight = 0,
    NSWritingDirectionRightToLeft = 1
};

typedef NS_ENUM(NSInteger, NSLineBreakMode) {
    NSLineBreakByWordWrapping = 0,
    NSLineBreakByCharWrapping,
    NSLineBreakByClipping,
    NSLineBreakByTruncatingHead,
    NSLineBreakByTruncatingTail,
    NSLineBreakByTruncatingMiddle
};

typedef NS_ENUM(NSInteger, NSLineBreakStrategy) {
    NSLineBreakStrategyNone = 0,
    NSLineBreakStrategyPushOut = 1 << 0,
    NSLineBreakStrategyHangulWordPriority = 1 << 1,
    NSLineBreakStrategyStandard = 0xFFFF
};

@class NSTextTab;

@interface NSParagraphStyle : NSObject <NSCopying, NSMutableCopying, NSSecureCoding>
@property (class, readonly, copy) NSParagraphStyle *defaultParagraphStyle;
+ (NSWritingDirection)defaultWritingDirectionForLanguage:(nullable NSString *)languageName;

@property (readonly) CGFloat lineSpacing;
@property (readonly) CGFloat paragraphSpacing;
@property (readonly) NSTextAlignment alignment;
@property (readonly) CGFloat headIndent;
@property (readonly) CGFloat tailIndent;
@property (readonly) CGFloat firstLineHeadIndent;
@property (readonly, copy) NSArray<NSTextTab *> *tabStops;
@property (readonly) CGFloat minimumLineHeight;
@property (readonly) CGFloat maximumLineHeight;
@property (readonly) NSLineBreakMode lineBreakMode;
@property (readonly) NSWritingDirection baseWritingDirection;
@property (readonly) CGFloat lineHeightMultiple;
@property (readonly) CGFloat paragraphSpacingBefore;
@property (readonly) float hyphenationFactor;
@property (readonly) CGFloat defaultTabInterval;
@property (readonly) BOOL allowsDefaultTighteningForTruncation;
@property (readonly) float tighteningFactorForTruncation;
@property (readonly) NSLineBreakStrategy lineBreakStrategy;
@property (readonly) BOOL usesDefaultHyphenation;
@property (readonly) NSInteger headerLevel;
@property (readonly, copy) NSArray *textLists;
@property (readonly, copy) NSArray *textBlocks;
@property (readonly) BOOL allowsHangingPunctuation;
@property (readonly) NSInteger listIntentOrdinal;
@property (readonly, copy) NSString *codeBlockIntentLanguageHint;
@end

@interface NSMutableParagraphStyle : NSParagraphStyle
@property (readwrite) CGFloat lineSpacing;
@property (readwrite) CGFloat paragraphSpacing;
@property (readwrite) NSTextAlignment alignment;
@property (readwrite) CGFloat headIndent;
@property (readwrite) CGFloat tailIndent;
@property (readwrite) CGFloat firstLineHeadIndent;
@property (readwrite, copy) NSArray<NSTextTab *> *tabStops;
@property (readwrite) CGFloat minimumLineHeight;
@property (readwrite) CGFloat maximumLineHeight;
@property (readwrite) NSLineBreakMode lineBreakMode;
@property (readwrite) NSWritingDirection baseWritingDirection;
@property (readwrite) CGFloat lineHeightMultiple;
@property (readwrite) CGFloat paragraphSpacingBefore;
@property (readwrite) float hyphenationFactor;
@property (readwrite) CGFloat defaultTabInterval;
@property (readwrite) BOOL allowsDefaultTighteningForTruncation;
@property (readwrite) float tighteningFactorForTruncation;
@property (readwrite) NSLineBreakStrategy lineBreakStrategy;
@property (readwrite) BOOL usesDefaultHyphenation;
@property (readwrite) NSInteger headerLevel;
@property (readwrite, copy) NSArray *textLists;
@property (readwrite, copy) NSArray *textBlocks;
@property (readwrite) BOOL allowsHangingPunctuation;
@property (readwrite) NSInteger listIntentOrdinal;
@property (readwrite, copy) NSString *codeBlockIntentLanguageHint;
- (void)addTabStop:(NSTextTab *)anObject;
- (void)removeTabStop:(NSTextTab *)anObject;
- (void)setParagraphStyle:(nullable NSParagraphStyle *)obj;
@end
NS_ASSUME_NONNULL_END
