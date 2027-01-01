/* The paragraphs around a character that are in a text block, table or list.  BSD-2-Clause, compiled with ARC.  Behaviour: test/rtfd_probe.m. */
#import "NSAttributedStringRanges.h"
#import "NSParagraphStyle.h"
#import "NSTextList.h"
#import "NSTextTableBlock.h"

@implementation NSAttributedString (NSAttributedStringKitAdditions)
- (NSRange)uifParagraphsAt:(NSUInteger)location where:(BOOL (^)(NSParagraphStyle *))holds {
    NSString *s = self.string;
    NSRange found = [s paragraphRangeForRange:NSMakeRange(location, 0)];
    if (location >= s.length || ![self attribute:@"NSParagraphStyle" atIndex:found.location effectiveRange:NULL] || !holds([self attribute:@"NSParagraphStyle" atIndex:found.location effectiveRange:NULL])) return NSMakeRange(NSNotFound, 0);
    while (found.location) {
        NSRange before = [s paragraphRangeForRange:NSMakeRange(found.location - 1, 0)];
        if (!holds([self attribute:@"NSParagraphStyle" atIndex:before.location effectiveRange:NULL])) break;
        found = NSUnionRange(before, found);
    }
    while (NSMaxRange(found) < s.length) {
        NSRange after = [s paragraphRangeForRange:NSMakeRange(NSMaxRange(found), 0)];
        if (!holds([self attribute:@"NSParagraphStyle" atIndex:after.location effectiveRange:NULL])) break;
        found = NSUnionRange(found, after);
    }
    return found;
}
- (NSRange)rangeOfTextBlock:(NSTextBlock *)block atIndex:(NSUInteger)location {
    return [self uifParagraphsAt:location where:^BOOL(NSParagraphStyle *p) { return p.textBlocks && [p.textBlocks indexOfObjectIdenticalTo:block] != NSNotFound; }];
}
- (NSRange)rangeOfTextTable:(NSTextTable *)table atIndex:(NSUInteger)location {
    return [self uifParagraphsAt:location where:^BOOL(NSParagraphStyle *p) {
        for (id b in p.textBlocks) if ([b isKindOfClass:[NSTextTableBlock class]] && [(NSTextTableBlock *)b table] == table) return YES;
        return NO;
    }];
}
- (NSRange)rangeOfTextList:(NSTextList *)list atIndex:(NSUInteger)location {
    return [self uifParagraphsAt:location where:^BOOL(NSParagraphStyle *p) { return p.textLists && [p.textLists indexOfObjectIdenticalTo:list] != NSNotFound; }];
}
- (NSInteger)itemNumberInTextList:(NSTextList *)list atIndex:(NSUInteger)location {
    NSRange range = [self rangeOfTextList:list atIndex:location];
    if (range.location == NSNotFound) return 0;
    NSInteger n = 0;
    for (NSUInteger at = range.location, next; at <= location; at = next) {
        [self.string getParagraphStart:NULL end:&next contentsEnd:NULL forRange:NSMakeRange(at, 0)];
        if ([(NSParagraphStyle *)[self attribute:@"NSParagraphStyle" atIndex:at effectiveRange:NULL] textLists].lastObject == list) n++;
    }
    return n;
}
@end
