/* NSTextBlock.h -- our NSTextBlock (UIFoundation), BSD-2-Clause.  Interface from the class dump of UIFoundation; behaviour (dimension numbers, storage, archive keys) from test/reflect_probe.m run against Apple's class.
 * The layout and drawing methods (rectForLayoutAtPoint:..., boundsRectForContentRect:..., drawBackgroundWithFrame:...) need the layout manager and are not here yet. */
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSUInteger, NSTextBlockValueType) { NSTextBlockAbsoluteValueType = 0, NSTextBlockPercentageValueType = 1 };
typedef NS_ENUM(NSInteger, NSTextBlockDimension) {
    NSTextBlockWidth = 0, NSTextBlockMinimumWidth = 1, NSTextBlockMaximumWidth = 2,
    NSTextBlockHeight = 4, NSTextBlockMinimumHeight = 5, NSTextBlockMaximumHeight = 6
};
typedef NS_ENUM(NSInteger, NSTextBlockLayer) { NSTextBlockPadding = -1, NSTextBlockBorder = 0, NSTextBlockMargin = 1 };
typedef NS_ENUM(NSUInteger, NSTextBlockVerticalAlignment) { NSTextBlockTopAlignment = 0, NSTextBlockMiddleAlignment = 1, NSTextBlockBottomAlignment = 2, NSTextBlockBaselineAlignment = 3 };

@interface NSTextBlock : NSObject <NSCopying, NSSecureCoding>
- (void)setValue:(CGFloat)val type:(NSTextBlockValueType)type forDimension:(NSTextBlockDimension)dimension;
- (CGFloat)valueForDimension:(NSTextBlockDimension)dimension;
- (NSTextBlockValueType)valueTypeForDimension:(NSTextBlockDimension)dimension;
- (void)setContentWidth:(CGFloat)val type:(NSTextBlockValueType)type;
@property (readonly) CGFloat contentWidth;
@property (readonly) NSTextBlockValueType contentWidthValueType;
- (void)setWidth:(CGFloat)val type:(NSTextBlockValueType)type forLayer:(NSTextBlockLayer)layer edge:(NSInteger)edge;
- (void)setWidth:(CGFloat)val type:(NSTextBlockValueType)type forLayer:(NSTextBlockLayer)layer;
- (CGFloat)widthForLayer:(NSTextBlockLayer)layer edge:(NSInteger)edge;
- (NSTextBlockValueType)widthValueTypeForLayer:(NSTextBlockLayer)layer edge:(NSInteger)edge;
@property NSTextBlockVerticalAlignment verticalAlignment;
@property (nullable, copy) id backgroundColor;   /* an NSColor */
- (void)setBorderColor:(nullable id)color;
- (void)setBorderColor:(nullable id)color forEdge:(NSInteger)edge;
- (nullable id)borderColorForEdge:(NSInteger)edge;
- (void)drawBackgroundWithFrame:(CGRect)frame inView:(nullable id)view characterRange:(NSRange)range layoutManager:(id)manager;
@end
NS_ASSUME_NONNULL_END
