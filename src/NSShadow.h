/* NSShadow: offset, blur and colour of the shadow under text and shapes.  BSD-2-Clause. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN
@interface NSShadow : NSObject <NSCopying, NSSecureCoding>
@property CGSize shadowOffset;
@property CGFloat shadowBlurRadius;
@property (nullable, strong) id shadowColor;        /* NSColor */
- (void)set;
@end
NS_ASSUME_NONNULL_END
