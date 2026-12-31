/* NSFont and NSFontDescriptor.  As on macOS they are toll-free bridged with CTFont and CTFontDescriptor: the objects are
 * CoreText's, their class is NSCTFont : UIFont : NSFont (NSCTFontDescriptor : UIFontDescriptor : NSFontDescriptor). */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>

@class NSFontDescriptor;

@interface NSFont : NSObject <NSCopying, NSSecureCoding>
+ (NSFont *)fontWithName:(NSString *)name size:(CGFloat)size;
+ (NSFont *)systemFontOfSize:(CGFloat)size;
@end
@interface UIFont : NSFont
@end

@interface NSFontDescriptor : NSObject <NSCopying, NSSecureCoding>
+ (NSFontDescriptor *)fontDescriptorWithFontAttributes:(NSDictionary *)attributes;
@end
@interface UIFontDescriptor : NSFontDescriptor
@end
