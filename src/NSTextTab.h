/* NSTextTab.h -- our NSTextTab (UIFoundation), BSD-2-Clause.  Interface from the class dump of UIFoundation; behaviour from test/paragraphstyle_probe.m run against Apple's class. */
#import <Foundation/Foundation.h>
#import "NSParagraphStyle.h"

NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSUInteger, NSTextTabType) {
    NSLeftTabStopType = 0,
    NSRightTabStopType,
    NSCenterTabStopType,
    NSDecimalTabStopType
};

typedef NSString *NSTextTabOptionKey NS_TYPED_ENUM;
extern NSTextTabOptionKey const NSTabColumnTerminatorsAttributeName;

@interface NSTextTab : NSObject <NSCopying, NSSecureCoding>
+ (NSCharacterSet *)columnTerminatorsForLocale:(nullable NSLocale *)aLocale;
- (instancetype)initWithTextAlignment:(NSTextAlignment)alignment location:(CGFloat)loc options:(NSDictionary<NSTextTabOptionKey, id> *)options;
- (instancetype)initWithType:(NSTextTabType)type location:(CGFloat)loc;
@property (readonly) NSTextAlignment alignment;
@property (readonly) CGFloat location;
@property (readonly, copy) NSDictionary<NSTextTabOptionKey, id> *options;
@end
NS_ASSUME_NONNULL_END
