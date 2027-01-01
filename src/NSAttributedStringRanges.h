/* Where a text block, a table or a list is in an attributed string.  BSD-2-Clause. */
#import <Foundation/Foundation.h>
@class NSTextBlock, NSTextTable, NSTextList;

@interface NSAttributedString (NSAttributedStringKitAdditions)
- (NSRange)rangeOfTextBlock:(NSTextBlock *)block atIndex:(NSUInteger)location;
- (NSRange)rangeOfTextTable:(NSTextTable *)table atIndex:(NSUInteger)location;
- (NSRange)rangeOfTextList:(NSTextList *)list atIndex:(NSUInteger)location;
- (NSInteger)itemNumberInTextList:(NSTextList *)list atIndex:(NSUInteger)location;
@end
