/* NSShadow.m -- archive keys and equality from -[NSShadow encodeWithCoder:] and -isEqual:.  BSD-2-Clause, compiled with ARC. */
#import "NSShadow.h"

@interface NSObject (UIFShadowColor)
+ (id)colorWithCalibratedRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a;
- (CGColorRef)CGColor;
- (CGContextRef)CGContext;
+ (id)currentContext;
@end

/* black, a third opaque: the colour of a new shadow (NSColor is AppKit's, looked up when the program runs) */
static id DefaultColor(void) {
    static id color;
    if (!color) color = [NSClassFromString(@"NSColor") colorWithCalibratedRed:0 green:0 blue:0 alpha:1.0 / 3];
    return color;
}

@implementation NSShadow
- (instancetype)init {
    if ((self = [super init])) _shadowColor = DefaultColor();
    return self;
}
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)coder {
    if (_shadowOffset.width != 0) [coder encodeDouble:_shadowOffset.width forKey:@"NSShadowHoriz"];
    if (_shadowOffset.height != 0) [coder encodeDouble:_shadowOffset.height forKey:@"NSShadowVert"];
    if (_shadowBlurRadius != 0) [coder encodeDouble:_shadowBlurRadius forKey:@"NSShadowBlurRadius"];
    if (_shadowColor != DefaultColor()) [coder encodeObject:_shadowColor forKey:@"NSShadowColor"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [self init])) {
        _shadowOffset = CGSizeMake([coder decodeDoubleForKey:@"NSShadowHoriz"], [coder decodeDoubleForKey:@"NSShadowVert"]);
        _shadowBlurRadius = [coder decodeDoubleForKey:@"NSShadowBlurRadius"];
        Class color = NSClassFromString(@"NSColor");
        if (color && [coder containsValueForKey:@"NSShadowColor"]) _shadowColor = [coder decodeObjectOfClass:color forKey:@"NSShadowColor"];
    }
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    NSShadow *s = [[[self class] allocWithZone:zone] init];
    s.shadowOffset = _shadowOffset;
    s.shadowBlurRadius = _shadowBlurRadius;
    s.shadowColor = _shadowColor;
    return s;
}
- (BOOL)isEqual:(id)other {
    if (other == self) return YES;
    if (![other isKindOfClass:[NSShadow class]]) return NO;
    NSShadow *s = other;
    return CGSizeEqualToSize(s.shadowOffset, _shadowOffset) && s.shadowBlurRadius == _shadowBlurRadius
        && (s.shadowColor == _shadowColor || [s.shadowColor isEqual:_shadowColor]);
}
- (NSUInteger)hash { return (NSUInteger)(_shadowOffset.width * 31 + _shadowOffset.height * 7 + _shadowBlurRadius); }
- (NSString *)description {
    NSMutableString *s = [NSMutableString stringWithFormat:@"NSShadow {%g, %g}", _shadowOffset.width, _shadowOffset.height];
    if (_shadowBlurRadius != 0) [s appendFormat:@" blur = %g", _shadowBlurRadius];
    if (_shadowColor != DefaultColor()) [s appendFormat:@" color = {%@}", _shadowColor];
    return s;
}
- (void)set {
    CGContextRef c = [[NSClassFromString(@"NSGraphicsContext") currentContext] CGContext];
    if (!c) return;
    /* the offset is in the context's base space: a flipped context does not turn it over */
    CGContextSetShadowWithColor(c, _shadowOffset, _shadowBlurRadius, [_shadowColor respondsToSelector:@selector(CGColor)] ? [_shadowColor CGColor] : NULL);
}
@end
