/* NSTextTab.m -- our NSTextTab (UIFoundation), BSD-2-Clause.  What it does is what the probe in test/paragraphstyle_probe.m sees in Apple's class. */
#import "NSTextTab.h"

@implementation NSTextTab {
    NSTextAlignment _alignment;
    CGFloat _location;
    NSDictionary *_options;
}

+ (BOOL)supportsSecureCoding { return YES; }

+ (NSCharacterSet *)columnTerminatorsForLocale:(NSLocale *)locale
{
    NSString *sep = [(locale ?: [NSLocale currentLocale]) objectForKey:NSLocaleDecimalSeparator] ?: @".";
    return sep.length == 1 ? [NSCharacterSet characterSetWithRange:NSMakeRange([sep characterAtIndex:0], 1)] : [NSCharacterSet characterSetWithCharactersInString:sep];
}

- (instancetype)initWithTextAlignment:(NSTextAlignment)alignment location:(CGFloat)loc options:(NSDictionary *)options
{
    self = [super init];
    if (self) { _alignment = alignment; _location = loc; _options = [options copy] ?: @{}; }
    return self;
}

- (instancetype)initWithType:(NSTextTabType)type location:(CGFloat)loc
{
    switch (type) {
    case NSRightTabStopType: return [self initWithTextAlignment:NSTextAlignmentRight location:loc options:@{}];
    case NSCenterTabStopType: return [self initWithTextAlignment:NSTextAlignmentCenter location:loc options:@{}];
    case NSDecimalTabStopType: return [self initWithTextAlignment:NSTextAlignmentNatural location:loc options:@{NSTabColumnTerminatorsAttributeName: [NSTextTab columnTerminatorsForLocale:[NSLocale currentLocale]]}];
    default: return [self initWithTextAlignment:NSTextAlignmentLeft location:loc options:@{}];
    }
}

- (instancetype)init { return [self initWithType:NSLeftTabStopType location:0]; }

- (NSTextAlignment)alignment { return _alignment; }
- (CGFloat)location { return _location; }
- (NSDictionary *)options { return _options; }

- (id)copyWithZone:(NSZone *)zone { return self; }
- (BOOL)isEqual:(id)o
{
    if (o == self) return YES;
    if (![o isKindOfClass:[NSTextTab class]]) return NO;
    NSTextTab *t = o;
    return t->_location == _location && t->_alignment == _alignment && [t->_options isEqual:_options];
}
- (NSUInteger)hash { return (NSUInteger)(_location * 16) ^ ((NSUInteger)_alignment << 24); }

- (NSString *)description
{
    const char *letter = "?";
    switch (_alignment) { case NSTextAlignmentLeft: letter = "L"; break; case NSTextAlignmentRight: letter = "R"; break; case NSTextAlignmentCenter: letter = "C"; break; case NSTextAlignmentJustified: letter = "J"; break; case NSTextAlignmentNatural: letter = "N"; break; default: break; }
    if (_alignment == NSTextAlignmentNatural && _options[NSTabColumnTerminatorsAttributeName]) letter = "D";   /* a decimal tab */
    NSString *o = _options.count ? [_options description] : @"";
    return [NSString stringWithFormat:@"%g%s%@", _location, letter, o];
}

- (void)encodeWithCoder:(NSCoder *)c
{
    /* archived with the old numbers of the alignment (right 1, center 2); zero values and empty options are left out */
    NSInteger al = _alignment == NSTextAlignmentRight ? 1 : _alignment == NSTextAlignmentCenter ? 2 : _alignment;
    NSInteger type = _alignment == NSTextAlignmentRight ? 1 : _alignment == NSTextAlignmentCenter ? 2 : _alignment == NSTextAlignmentNatural ? 3 : 0;
    if (_location) [c encodeDouble:_location forKey:@"NSLocation"];
    if (al && _options.count) [c encodeInteger:al forKey:@"NSTextAlignment"];   /* only a tab made with options carries it; the others have the type */
    if (type) [c encodeInteger:type forKey:@"NSType"];
    if (_options.count) [c encodeObject:_options forKey:@"NSTabOptions"];
}

- (instancetype)initWithCoder:(NSCoder *)c
{
    NSSet *classes = [NSSet setWithObjects:[NSDictionary class], [NSString class], [NSCharacterSet class], [NSNumber class], nil];
    NSDictionary *opts = [c decodeObjectOfClasses:classes forKey:@"NSTabOptions"];
    NSInteger a = [c decodeIntegerForKey:@"NSTextAlignment"], ty = [c decodeIntegerForKey:@"NSType"];
    NSTextAlignment al = [c containsValueForKey:@"NSTextAlignment"] ? (a == 1 ? NSTextAlignmentRight : a == 2 ? NSTextAlignmentCenter : (NSTextAlignment)a) : (ty == 1 ? NSTextAlignmentRight : ty == 2 ? NSTextAlignmentCenter : ty == 3 ? NSTextAlignmentNatural : NSTextAlignmentLeft);
    return [self initWithTextAlignment:al location:[c decodeDoubleForKey:@"NSLocation"] options:opts ?: @{}];
}
@end

NSTextTabOptionKey const NSTabColumnTerminatorsAttributeName = @"NSTabColumnTerminatorsAttributeName";
