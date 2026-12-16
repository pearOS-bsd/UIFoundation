/* NSTextList.m -- our NSTextList (UIFoundation), BSD-2-Clause.  What it does is what test/reflect_probe.m sees in Apple's class on macOS 26:
 * the markers for every format and for item numbers -1 ... 4000 (alphabetic markers are one character: 'a' + (n - 1) % 26 for n > 0 and 'a' + (n - 1) below; roman numbers only from 1 to 3999, outside
 * them the decimal text (below 1) or nothing (above); octal and hexadecimal take the number as unsigned), identity for equality, copies that are new objects, the archive keys. */
#import "NSTextList.h"

@implementation NSTextList {
    NSString *_format;
    NSUInteger _options;
    NSInteger _start;
    id _attachment;
}

+ (BOOL)supportsSecureCoding { return YES; }
+ (BOOL)includesTextListMarkers { return NO; }

- (instancetype)initWithMarkerFormat:(NSString *)format options:(NSUInteger)mask startingItemNumber:(NSInteger)n
{
    self = [super init];
    if (self) { _format = [format copy] ?: @""; _options = mask; _start = n; }
    return self;
}
- (instancetype)initWithMarkerFormat:(NSString *)format options:(NSUInteger)mask { return [self initWithMarkerFormat:format options:mask startingItemNumber:1]; }
- (instancetype)init { return [self initWithMarkerFormat:@"" options:0 startingItemNumber:1]; }

- (NSString *)markerFormat { return _format; }
- (NSTextListOptions)listOptions { return _options; }
- (NSUInteger)options { return _options; }
- (NSInteger)startingItemNumber { return _start; }
- (void)setStartingItemNumber:(NSInteger)n { _start = n; }
- (id)markerTextAttachment { return _attachment; }
- (void)setMarkerTextAttachment:(id)a { _attachment = a; }

static NSString *Token(NSString *fmt, NSRange *range)
{
    NSRange open = [fmt rangeOfString:@"{"], close = [fmt rangeOfString:@"}"];
    if (open.location == NSNotFound || close.location == NSNotFound || close.location < open.location) return nil;
    *range = NSMakeRange(open.location, close.location - open.location + 1);
    return [fmt substringWithRange:NSMakeRange(open.location + 1, close.location - open.location - 1)];
}

- (BOOL)isOrdered
{
    NSRange r; NSString *t = Token(_format, &r);
    static NSSet *ordered; static dispatch_once_t once;
    dispatch_once(&once, ^{ ordered = [NSSet setWithObjects:@"decimal", @"lower-roman", @"upper-roman", @"lower-alpha", @"upper-alpha", @"lower-latin", @"upper-latin", @"lower-hexadecimal", @"upper-hexadecimal", @"octal", nil]; });
    return t && [ordered containsObject:t];
}

static NSString *Roman(NSInteger n, BOOL upper)
{
    if (n < 1) return [NSString stringWithFormat:@"%ld", (long)n];
    if (n > 3999) return @"";
    const char *syms[] = {"m","cm","d","cd","c","xc","l","xl","x","ix","v","iv","i"}; const int vals[] = {1000,900,500,400,100,90,50,40,10,9,5,4,1};
    NSMutableString *s = [NSMutableString string];
    for (int i = 0; i < 13; i++) while (n >= vals[i]) { [s appendFormat:@"%s", syms[i]]; n -= vals[i]; }
    return upper ? [s uppercaseString] : s;
}

static NSString *Letter(NSInteger n, unichar base)
{
    unichar c = n > 0 ? (unichar)(base + (n - 1) % 26) : (unichar)(base + (n - 1));
    return [NSString stringWithCharacters:&c length:1];
}

- (NSString *)markerForItemNumber:(NSInteger)n
{
    NSRange r; NSString *t = Token(_format, &r);
    if (!t) return _format;
    NSString *m;
    if ([t isEqualToString:@"decimal"]) m = [NSString stringWithFormat:@"%ld", (long)n];
    else if ([t isEqualToString:@"lower-roman"]) m = Roman(n, NO);
    else if ([t isEqualToString:@"upper-roman"]) m = Roman(n, YES);
    else if ([t isEqualToString:@"lower-alpha"] || [t isEqualToString:@"lower-latin"]) m = Letter(n, 'a');
    else if ([t isEqualToString:@"upper-alpha"] || [t isEqualToString:@"upper-latin"]) m = Letter(n, 'A');
    else if ([t isEqualToString:@"octal"]) m = [NSString stringWithFormat:@"%lo", (unsigned long)n];
    else if ([t isEqualToString:@"lower-hexadecimal"]) m = [NSString stringWithFormat:@"%lx", (unsigned long)n];
    else if ([t isEqualToString:@"upper-hexadecimal"]) m = [NSString stringWithFormat:@"%lX", (unsigned long)n];
    else if ([t isEqualToString:@"disc"]) m = @"•";
    else if ([t isEqualToString:@"circle"]) m = @"◦";
    else if ([t isEqualToString:@"square"]) m = @"▪";
    else if ([t isEqualToString:@"hyphen"]) m = @"⁃";
    else if ([t isEqualToString:@"check"]) m = @"✓";
    else if ([t isEqualToString:@"diamond"]) m = @"◆";
    else if ([t isEqualToString:@"box"]) m = @"▫";
    else if ([t isEqualToString:@"none"]) m = @"";
    else m = t;
    return [_format stringByReplacingCharactersInRange:r withString:m];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSTextList *c = [[NSTextList alloc] initWithMarkerFormat:_format options:_options startingItemNumber:_start];
    c->_attachment = _attachment;
    return c;
}

- (NSString *)description
{
    NSMutableString *d = [NSMutableString stringWithFormat:@"%@ %p format <%@>", NSStringFromClass([self class]), self, _format];
    if (_options) [d appendFormat:@" options %p", (void *)_options];
    if (_start != 1) [d appendFormat:@" start at %ld", (long)_start];
    return d;
}

- (void)encodeWithCoder:(NSCoder *)c
{
    [c encodeObject:_format forKey:@"NSMarkerFormat"];
    [c encodeObject:_attachment forKey:@"NSMarkerTextAttachment"];
    if (_options) [c encodeInteger:_options forKey:@"NSOptions"];
    if (_start != 1) [c encodeInteger:_start forKey:@"NSStart"];
}

- (instancetype)initWithCoder:(NSCoder *)c
{
    NSString *f = [c decodeObjectOfClass:[NSString class] forKey:@"NSMarkerFormat"];
    self = [self initWithMarkerFormat:f options:[c decodeIntegerForKey:@"NSOptions"] startingItemNumber:[c containsValueForKey:@"NSStart"] ? [c decodeIntegerForKey:@"NSStart"] : 1];
    if (self) _attachment = [c decodeObjectForKey:@"NSMarkerTextAttachment"];
    return self;
}
@end
