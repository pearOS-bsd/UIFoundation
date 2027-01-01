/* NSLayoutManager (TextKit 1): lines of a text storage in text containers.  BSD-2-Clause. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "NSTextContainer.h"
#import "NSTextStorage.h"

NS_ASSUME_NONNULL_BEGIN
typedef uint32_t NSGlyphProperty_t;

@interface NSLayoutManager : NSObject
@property (nullable, unsafe_unretained) NSTextStorage *textStorage;
@property (readonly, copy) NSArray<NSTextContainer *> *textContainers;
@property (nullable, unsafe_unretained) id delegate;
@property BOOL usesFontLeading, showsInvisibleCharacters, showsControlCharacters, allowsNonContiguousLayout, backgroundLayoutEnabled, usesDefaultHyphenation;
@property (readonly) BOOL hasNonContiguousLayout;
- (NSUInteger)firstUnlaidCharacterIndex;
- (NSUInteger)firstUnlaidGlyphIndex;
@property float hyphenationFactor;
@property NSInteger typesetterBehavior;

- (void)addTextContainer:(NSTextContainer *)container;
- (void)insertTextContainer:(NSTextContainer *)container atIndex:(NSUInteger)index;
- (void)removeTextContainerAtIndex:(NSUInteger)index;
- (void)replaceTextStorage:(NSTextStorage *)storage;
@property (readonly) NSUInteger numberOfGlyphs;
- (CGGlyph)CGGlyphAtIndex:(NSUInteger)glyph;
- (NSInteger)propertyForGlyphAtIndex:(NSUInteger)glyph;
- (NSUInteger)characterIndexForGlyphAtIndex:(NSUInteger)glyph;
- (NSUInteger)glyphIndexForCharacterAtIndex:(NSUInteger)character;
- (NSRange)glyphRangeForCharacterRange:(NSRange)range actualCharacterRange:(nullable NSRangePointer)actual;
- (NSRange)characterRangeForGlyphRange:(NSRange)range actualGlyphRange:(nullable NSRangePointer)actual;
- (void)ensureGlyphsForCharacterRange:(NSRange)range;
- (void)ensureGlyphsForGlyphRange:(NSRange)range;
- (void)ensureLayoutForCharacterRange:(NSRange)range;
- (void)ensureLayoutForGlyphRange:(NSRange)range;
- (void)ensureLayoutForTextContainer:(NSTextContainer *)container;
- (void)ensureLayoutForBoundingRect:(CGRect)bounds inTextContainer:(NSTextContainer *)container;
- (void)invalidateLayoutForCharacterRange:(NSRange)range actualCharacterRange:(nullable NSRangePointer)actual;
- (void)invalidateGlyphsForCharacterRange:(NSRange)range changeInLength:(NSInteger)delta actualCharacterRange:(nullable NSRangePointer)actual;
- (void)invalidateDisplayForCharacterRange:(NSRange)range;
- (void)invalidateDisplayForGlyphRange:(NSRange)range;
- (nullable NSTextContainer *)textContainerForGlyphAtIndex:(NSUInteger)glyph effectiveRange:(nullable NSRangePointer)range;
- (CGRect)usedRectForTextContainer:(NSTextContainer *)container;
- (NSRange)glyphRangeForTextContainer:(NSTextContainer *)container;
- (CGRect)lineFragmentRectForGlyphAtIndex:(NSUInteger)glyph effectiveRange:(nullable NSRangePointer)range;
- (CGRect)lineFragmentUsedRectForGlyphAtIndex:(NSUInteger)glyph effectiveRange:(nullable NSRangePointer)range;
- (CGPoint)locationForGlyphAtIndex:(NSUInteger)glyph;
@property (readonly) CGRect extraLineFragmentRect, extraLineFragmentUsedRect;
@property (nullable, readonly) NSTextContainer *extraLineFragmentTextContainer;
- (void)enumerateLineFragmentsForGlyphRange:(NSRange)range usingBlock:(void (^)(CGRect rect, CGRect usedRect, NSTextContainer *container, NSRange glyphRange, BOOL *stop))block;
- (CGRect)boundingRectForGlyphRange:(NSRange)range inTextContainer:(NSTextContainer *)container;
- (NSRange)glyphRangeForBoundingRect:(CGRect)bounds inTextContainer:(NSTextContainer *)container;
- (NSRange)glyphRangeForBoundingRectWithoutAdditionalLayout:(CGRect)bounds inTextContainer:(NSTextContainer *)container;
- (NSUInteger)glyphIndexForPoint:(CGPoint)point inTextContainer:(NSTextContainer *)container fractionOfDistanceThroughGlyph:(nullable CGFloat *)fraction;
- (NSUInteger)glyphIndexForPoint:(CGPoint)point inTextContainer:(NSTextContainer *)container;
- (CGFloat)fractionOfDistanceThroughGlyphForPoint:(CGPoint)point inTextContainer:(NSTextContainer *)container;
- (NSUInteger)characterIndexForPoint:(CGPoint)point inTextContainer:(NSTextContainer *)container fractionOfDistanceBetweenInsertionPoints:(nullable CGFloat *)fraction;
- (void)drawBackgroundForGlyphRange:(NSRange)range atPoint:(CGPoint)origin;
- (void)drawGlyphsForGlyphRange:(NSRange)range atPoint:(CGPoint)origin;
- (CGFloat)defaultLineHeightForFont:(id)font;
- (CGFloat)defaultBaselineOffsetForFont:(id)font;
@end
NS_ASSUME_NONNULL_END
