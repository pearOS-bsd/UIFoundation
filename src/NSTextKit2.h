/* TextKit 2: ranges, elements, the content manager and storage, the layout manager with its fragments, selections and the viewport.  BSD-2-Clause.
 * Interfaces from Apple's public API and from what UIFoundation does on macOS 26.7.2 (test/textkit2_probe.m). */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import "NSTextContainer.h"
#import "NSTextStorage.h"

NS_ASSUME_NONNULL_BEGIN
@class NSTextElement, NSTextContentManager, NSTextLayoutManager, NSTextLayoutFragment, NSTextLineFragment, NSTextSelection, NSTextSelectionNavigation,
    NSTextViewportLayoutController;

@protocol NSTextLocation <NSObject>
- (NSComparisonResult)compare:(id<NSTextLocation>)location;
@end

/* the location of NSTextContentStorage: a character index */
@interface NSCountableTextLocation : NSObject <NSTextLocation, NSCopying>
- (instancetype)initWithIndex:(NSInteger)index;
@property (readonly) NSInteger characterIndex;
@end

@interface NSTextRange : NSObject
- (nullable instancetype)initWithLocation:(id<NSTextLocation>)location endLocation:(nullable id<NSTextLocation>)endLocation;
- (instancetype)initWithLocation:(id<NSTextLocation>)location;
@property (readonly) id<NSTextLocation> location, endLocation;
@property (readonly, getter=isEmpty) BOOL empty;
- (BOOL)isEqualToTextRange:(NSTextRange *)range;
- (BOOL)containsLocation:(id<NSTextLocation>)location;
- (BOOL)containsRange:(NSTextRange *)range;
- (BOOL)intersectsWithTextRange:(NSTextRange *)range;
- (nullable instancetype)textRangeByIntersectingWithTextRange:(NSTextRange *)range;
- (instancetype)textRangeByFormingUnionWithTextRange:(NSTextRange *)range;
@end

@interface NSTextElement : NSObject
- (instancetype)initWithTextContentManager:(nullable NSTextContentManager *)manager;
@property (nullable, weak) NSTextContentManager *textContentManager;
@property (nullable, strong) NSTextRange *elementRange;
@property (readonly, copy) NSArray<NSTextElement *> *childElements;
@property (nullable, readonly, weak) NSTextElement *parentElement;
@property (readonly) BOOL isRepresentedElement;
@end

@interface NSTextParagraph : NSTextElement
- (instancetype)initWithAttributedString:(nullable NSAttributedString *)string;
@property (readonly, strong) NSAttributedString *attributedString;
@property (nullable, readonly, strong) NSTextRange *paragraphContentRange, *paragraphSeparatorRange;
@end

typedef NS_OPTIONS(NSUInteger, NSTextContentManagerEnumerationOptions) { NSTextContentManagerEnumerationOptionsNone = 0, NSTextContentManagerEnumerationOptionsReverse = 1 };

@interface NSTextContentManager : NSObject
@property (nullable, weak) id delegate;
@property (readonly, copy) NSArray<NSTextLayoutManager *> *textLayoutManagers;
@property (nullable, strong) NSTextLayoutManager *primaryTextLayoutManager;
@property (readonly) BOOL hasEditingTransaction;
@property BOOL automaticallySynchronizesTextLayoutManagers, automaticallySynchronizesToBackingStore;
@property (readonly, strong) NSTextRange *documentRange;
- (void)addTextLayoutManager:(NSTextLayoutManager *)manager;
- (void)removeTextLayoutManager:(NSTextLayoutManager *)manager;
- (void)synchronizeTextLayoutManagers:(nullable void (^)(NSError *_Nullable error))completionHandler;
- (NSArray<NSTextElement *> *)textElementsForRange:(NSTextRange *)range;
- (void)performEditingTransactionUsingBlock:(void (NS_NOESCAPE ^)(void))transaction;
- (void)recordEditActionInRange:(NSTextRange *)original newTextRange:(NSTextRange *)changed;
- (nullable id<NSTextLocation>)locationFromLocation:(id<NSTextLocation>)location withOffset:(NSInteger)offset;
- (NSInteger)offsetFromLocation:(id<NSTextLocation>)from toLocation:(id<NSTextLocation>)to;
- (nullable id<NSTextLocation>)enumerateTextElementsFromLocation:(nullable id<NSTextLocation>)location options:(NSTextContentManagerEnumerationOptions)options
                                                      usingBlock:(BOOL (NS_NOESCAPE ^)(NSTextElement *element))block;
@end

@interface NSTextContentStorage : NSTextContentManager <NSTextStorageObserving>
@property (nullable, copy) NSAttributedString *attributedString;
- (nullable NSAttributedString *)attributedStringForTextElement:(NSTextElement *)element;
- (nullable NSTextElement *)textElementForAttributedString:(NSAttributedString *)string;
- (nullable NSTextRange *)adjustedTextRangeForTextRange:(NSTextRange *)range forEditingTextSelection:(BOOL)editing;
@end

typedef NS_ENUM(NSInteger, NSTextLayoutFragmentState) {
    NSTextLayoutFragmentStateNone, NSTextLayoutFragmentStateEstimatedUsageBounds, NSTextLayoutFragmentStateCalculatedUsageBounds, NSTextLayoutFragmentStateLayoutAvailable };
typedef NS_OPTIONS(NSUInteger, NSTextLayoutFragmentEnumerationOptions) {
    NSTextLayoutFragmentEnumerationOptionsNone = 0, NSTextLayoutFragmentEnumerationOptionsReverse = 1, NSTextLayoutFragmentEnumerationOptionsEstimatesSize = 2,
    NSTextLayoutFragmentEnumerationOptionsEnsuresLayout = 4, NSTextLayoutFragmentEnumerationOptionsEnsuresExtraLineFragment = 8 };
typedef NS_ENUM(NSInteger, NSTextLayoutManagerSegmentType) {
    NSTextLayoutManagerSegmentTypeStandard, NSTextLayoutManagerSegmentTypeSelection, NSTextLayoutManagerSegmentTypeHighlight };

@interface NSTextLineFragment : NSObject
- (instancetype)initWithAttributedString:(NSAttributedString *)string range:(NSRange)range;
- (instancetype)initWithString:(NSString *)string attributes:(NSDictionary *)attributes range:(NSRange)range;
@property (readonly, strong) NSAttributedString *attributedString;
@property (readonly) NSRange characterRange;
@property (readonly) CGRect typographicBounds;
@property (readonly) CGPoint glyphOrigin;
- (void)drawAtPoint:(CGPoint)point inContext:(CGContextRef)context;
- (CGPoint)locationForCharacterAtIndex:(NSInteger)index;
- (NSInteger)characterIndexForPoint:(CGPoint)point;
- (CGFloat)fractionOfDistanceThroughGlyphForPoint:(CGPoint)point;
@end

@interface NSTextLayoutFragment : NSObject
- (instancetype)initWithTextElement:(NSTextElement *)element range:(nullable NSTextRange *)rangeInElement;
@property (nullable, readonly, weak) NSTextLayoutManager *textLayoutManager;
@property (nullable, readonly, weak) NSTextElement *textElement;
@property (nullable, readonly) NSTextRange *rangeInElement;
@property (readonly, copy) NSArray<NSTextLineFragment *> *textLineFragments;
@property (readonly) NSTextLayoutFragmentState state;
@property (readonly) CGRect layoutFragmentFrame, renderingSurfaceBounds;
@property (readonly) CGFloat leadingPadding, trailingPadding, topMargin, bottomMargin;
- (void)invalidateLayout;
- (void)drawAtPoint:(CGPoint)point inContext:(CGContextRef)context;
@end

@interface NSTextLayoutManager : NSObject
@property (nullable, weak) id delegate;
@property (nullable, readonly, weak) NSTextContentManager *textContentManager;
@property (nullable, strong) NSTextContainer *textContainer;
@property BOOL usesFontLeading, limitsLayoutForSuspiciousContents, usesHyphenation;
@property (readonly) CGRect usageBoundsForTextContainer;
@property (readonly, strong) NSTextViewportLayoutController *textViewportLayoutController;
@property (copy) NSArray<NSTextSelection *> *textSelections;
@property (strong) NSTextSelectionNavigation *textSelectionNavigation;
@property (nullable, readonly) NSTextRange *documentRange;
- (void)replaceTextContentManager:(NSTextContentManager *)manager;
- (void)ensureLayoutForRange:(NSTextRange *)range;
- (void)ensureLayoutForBounds:(CGRect)bounds;
- (void)invalidateLayoutForRange:(NSTextRange *)range;
@property (nullable, copy, nonatomic) void (^renderingAttributesValidator)(NSTextLayoutManager *textLayoutManager, NSTextLayoutFragment *textLayoutFragment);
- (void)enumerateRenderingAttributesFromLocation:(id<NSTextLocation>)location reverse:(BOOL)reverse
    usingBlock:(BOOL (NS_NOESCAPE ^)(NSTextLayoutManager *textLayoutManager, NSDictionary *attributes, NSTextRange *textRange))block;
- (void)setRenderingAttributes:(NSDictionary *)renderingAttributes forTextRange:(NSTextRange *)textRange;
- (void)addRenderingAttribute:(NSAttributedStringKey)renderingAttribute value:(nullable id)value forTextRange:(NSTextRange *)textRange;
- (void)removeRenderingAttribute:(NSAttributedStringKey)renderingAttribute forTextRange:(NSTextRange *)textRange;
- (void)invalidateRenderingAttributesForTextRange:(NSTextRange *)textRange;
- (nullable NSTextLayoutFragment *)textLayoutFragmentForPosition:(CGPoint)position;
- (nullable NSTextLayoutFragment *)textLayoutFragmentForLocation:(id<NSTextLocation>)location;
- (nullable id<NSTextLocation>)enumerateTextLayoutFragmentsFromLocation:(nullable id<NSTextLocation>)location options:(NSTextLayoutFragmentEnumerationOptions)options
                                                             usingBlock:(BOOL (NS_NOESCAPE ^)(NSTextLayoutFragment *fragment))block;
- (void)enumerateTextSegmentsInRange:(NSTextRange *)range type:(NSTextLayoutManagerSegmentType)type options:(NSUInteger)options
                          usingBlock:(BOOL (NS_NOESCAPE ^)(NSTextRange *_Nullable segmentRange, CGRect frame, CGFloat baseline, NSTextContainer *container))block;
- (void)replaceContentsInRange:(NSTextRange *)range withTextElements:(NSArray<NSTextElement *> *)elements;
- (void)replaceContentsInRange:(NSTextRange *)range withAttributedString:(NSAttributedString *)string;
@end

typedef NS_ENUM(NSInteger, NSTextSelectionGranularity) {
    NSTextSelectionGranularityCharacter, NSTextSelectionGranularityWord, NSTextSelectionGranularityParagraph, NSTextSelectionGranularityLine,
    NSTextSelectionGranularitySentence };
typedef NS_ENUM(NSInteger, NSTextSelectionAffinity) { NSTextSelectionAffinityUpstream, NSTextSelectionAffinityDownstream };

@interface NSTextSelection : NSObject
- (instancetype)initWithRanges:(NSArray<NSTextRange *> *)ranges affinity:(NSTextSelectionAffinity)affinity granularity:(NSTextSelectionGranularity)granularity;
- (instancetype)initWithRange:(NSTextRange *)range affinity:(NSTextSelectionAffinity)affinity granularity:(NSTextSelectionGranularity)granularity;
- (instancetype)initWithLocation:(id<NSTextLocation>)location affinity:(NSTextSelectionAffinity)affinity;
@property (readonly, copy) NSArray<NSTextRange *> *textRanges;
@property (readonly) NSTextSelectionGranularity granularity;
@property (readonly) NSTextSelectionAffinity affinity;
@property (getter=isTransient) BOOL transient;
@property (getter=isLogical) BOOL logical;
@property CGFloat anchorPositionOffset;
@property (nullable, strong) id<NSTextLocation> secondarySelectionLocation;
@property (copy) NSDictionary *typingAttributes;
- (NSTextSelection *)textSelectionWithTextRanges:(NSArray<NSTextRange *> *)ranges;
@end

typedef NS_ENUM(NSInteger, NSTextSelectionNavigationDirection) {
    NSTextSelectionNavigationDirectionForward, NSTextSelectionNavigationDirectionBackward, NSTextSelectionNavigationDirectionRight,
    NSTextSelectionNavigationDirectionLeft, NSTextSelectionNavigationDirectionUp, NSTextSelectionNavigationDirectionDown };
typedef NS_ENUM(NSInteger, NSTextSelectionNavigationDestination) {
    NSTextSelectionNavigationDestinationCharacter, NSTextSelectionNavigationDestinationWord, NSTextSelectionNavigationDestinationLine,
    NSTextSelectionNavigationDestinationSentence, NSTextSelectionNavigationDestinationParagraph, NSTextSelectionNavigationDestinationContainer,
    NSTextSelectionNavigationDestinationDocument };
typedef NS_OPTIONS(NSUInteger, NSTextSelectionNavigationModifier) { NSTextSelectionNavigationModifierExtend = 1, NSTextSelectionNavigationModifierVisual = 2, NSTextSelectionNavigationModifierMultiple = 4 };

@interface NSTextSelectionNavigation : NSObject
- (instancetype)initWithDataSource:(id)dataSource;
@property (nullable, readonly, weak) id textSelectionDataSource;
@property BOOL allowsNonContiguousRanges, rotatesCoordinateSystemForLayoutOrientation;
- (void)flushLayoutCache;
- (nullable NSTextSelection *)destinationSelectionForTextSelection:(NSTextSelection *)selection direction:(NSTextSelectionNavigationDirection)direction
    destination:(NSTextSelectionNavigationDestination)destination extending:(BOOL)extending confined:(BOOL)confined;
- (NSArray<NSTextSelection *> *)textSelectionsInteractingAtPoint:(CGPoint)point inContainerAtLocation:(id<NSTextLocation>)containerLocation
    anchors:(NSArray<NSTextSelection *> *)anchors modifiers:(NSTextSelectionNavigationModifier)modifiers selecting:(BOOL)selecting bounds:(CGRect)bounds;
- (NSTextSelection *)textSelectionForSelectionGranularity:(NSTextSelectionGranularity)granularity enclosingTextSelection:(NSTextSelection *)selection;
@end

@protocol NSTextViewportLayoutControllerDelegate <NSObject>
- (CGRect)viewportBoundsForTextViewportLayoutController:(NSTextViewportLayoutController *)controller;
- (void)textViewportLayoutController:(NSTextViewportLayoutController *)controller configureRenderingSurfaceForTextLayoutFragment:(NSTextLayoutFragment *)fragment;
@optional
- (void)textViewportLayoutControllerWillLayout:(NSTextViewportLayoutController *)controller;
- (void)textViewportLayoutControllerDidLayout:(NSTextViewportLayoutController *)controller;
@end

@interface NSTextViewportLayoutController : NSObject
- (instancetype)initWithTextLayoutManager:(NSTextLayoutManager *)manager;
@property (nullable, weak) id<NSTextViewportLayoutControllerDelegate> delegate;
@property (nullable, readonly, weak) NSTextLayoutManager *textLayoutManager;
@property (readonly) CGRect viewportBounds;
@property (nullable, readonly) NSTextRange *viewportRange;
- (void)layoutViewport;
- (void)adjustViewportByVerticalOffset:(CGFloat)offset;
- (CGFloat)relocateViewportToTextLocation:(id<NSTextLocation>)location;
@end

/* what the selection navigation asks of our layout manager */
@interface NSTextLayoutManager (UIFNavigation)
- (NSString *)uifString;
- (NSRange)uifLineRangeAt:(NSUInteger)index contentsEnd:(NSUInteger *)contentsEnd;
- (CGFloat)uifXOfCharacter:(NSUInteger)index;
/* the location a line above or below, nearest to x (a caret x in container coordinates) */
- (NSUInteger)uifIndexByMovingFrom:(NSUInteger)index lines:(NSInteger)delta x:(CGFloat)x;
- (NSUInteger)uifIndexFrom:(NSUInteger)index atX:(CGFloat)x;
- (NSUInteger)uifIndexForPoint:(CGPoint)point affinity:(NSTextSelectionAffinity *)affinity;
@end
NS_ASSUME_NONNULL_END
