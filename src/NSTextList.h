/* NSTextList.h -- our NSTextList (UIFoundation), BSD-2-Clause.  Interface from the class dump of UIFoundation; behaviour from test/reflect_probe.m run against Apple's class. */
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
typedef NSString *NSTextListMarkerFormat NS_TYPED_ENUM;
typedef NS_OPTIONS(NSUInteger, NSTextListOptions) {
    NSTextListPrependEnclosingMarker = (1 << 0)
};

@interface NSTextList : NSObject <NSCopying, NSSecureCoding>
- (instancetype)initWithMarkerFormat:(NSTextListMarkerFormat)format options:(NSUInteger)mask;
- (instancetype)initWithMarkerFormat:(NSTextListMarkerFormat)format options:(NSUInteger)mask startingItemNumber:(NSInteger)startingItemNumber;
@property (readonly, copy) NSTextListMarkerFormat markerFormat;
@property (readonly) NSTextListOptions listOptions;
@property (readonly) NSUInteger options;
@property NSInteger startingItemNumber;
@property (readonly, getter=isOrdered) BOOL ordered;
@property (nullable, strong) id markerTextAttachment;
- (NSString *)markerForItemNumber:(NSInteger)itemNum;
+ (BOOL)includesTextListMarkers;
@end
NS_ASSUME_NONNULL_END
