/* NSTextTableBlock.h -- our NSTextTableBlock (UIFoundation), BSD-2-Clause.  Interface from the class dump of UIFoundation. */
#import <Foundation/Foundation.h>
#import "NSTextBlock.h"

NS_ASSUME_NONNULL_BEGIN
@class NSTextTable;

@interface NSTextTableBlock : NSTextBlock <NSSecureCoding>
- (instancetype)initWithTable:(NSTextTable *)table startingRow:(NSInteger)row rowSpan:(NSInteger)rowSpan startingColumn:(NSInteger)col columnSpan:(NSInteger)colSpan;
@property (readonly, strong) NSTextTable *table;
@property (readonly) NSInteger startingRow;
@property (readonly) NSInteger rowSpan;
@property (readonly) NSInteger startingColumn;
@property (readonly) NSInteger columnSpan;
@end
NS_ASSUME_NONNULL_END
