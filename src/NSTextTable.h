/* NSTextTable.h -- our NSTextTable (UIFoundation), BSD-2-Clause.  Interface from the class dump of UIFoundation; behaviour from test/reflect_probe.m run against Apple's class. */
#import <Foundation/Foundation.h>
#import "NSTextBlock.h"

NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSUInteger, NSTextTableLayoutAlgorithm) { NSTextTableAutomaticLayoutAlgorithm = 0, NSTextTableFixedLayoutAlgorithm = 1 };

@interface NSTextTable : NSTextBlock <NSSecureCoding>
@property NSUInteger numberOfColumns;
@property NSTextTableLayoutAlgorithm layoutAlgorithm;
@property BOOL collapsesBorders;
@property BOOL hidesEmptyCells;
@end
NS_ASSUME_NONNULL_END
