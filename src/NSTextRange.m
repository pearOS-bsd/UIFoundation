/* NSTextRange and NSCountableTextLocation.  BSD-2-Clause, compiled with ARC.  Behaviour: test/textkit2_probe.m. */
#import "NSTextKit2.h"

@implementation NSCountableTextLocation
- (instancetype)initWithIndex:(NSInteger)index {
    if ((self = [super init])) _characterIndex = index;
    return self;
}
- (id)copyWithZone:(NSZone *)zone { return self; }
- (NSComparisonResult)compare:(id<NSTextLocation>)location {
    if (![(id)location isKindOfClass:[NSCountableTextLocation class]])
        [NSException raise:NSInvalidArgumentException format:@"-[NSCountableTextLocation compare:] receiving unmatching type %@", location];
    NSInteger other = ((NSCountableTextLocation *)location).characterIndex;
    return _characterIndex < other ? NSOrderedAscending : _characterIndex > other ? NSOrderedDescending : NSOrderedSame;
}
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[NSCountableTextLocation class]] && ((NSCountableTextLocation *)o).characterIndex == _characterIndex; }
- (NSUInteger)hash { return (NSUInteger)_characterIndex; }
- (NSString *)description { return [NSString stringWithFormat:@"%ld", (long)_characterIndex]; }
@end

@implementation NSTextRange
- (instancetype)initWithLocation:(id<NSTextLocation>)location endLocation:(id<NSTextLocation>)endLocation {
    if (!location) return nil;
    if (endLocation && [location compare:endLocation] == NSOrderedDescending) return nil;
    if ((self = [super init])) { _location = location; _endLocation = endLocation ?: location; }
    return self;
}
- (instancetype)initWithLocation:(id<NSTextLocation>)location { return [self initWithLocation:location endLocation:location]; }
- (BOOL)isEmpty { return [_location compare:_endLocation] == NSOrderedSame; }
- (BOOL)isEqualToTextRange:(NSTextRange *)r { return [_location compare:r.location] == NSOrderedSame && [_endLocation compare:r.endLocation] == NSOrderedSame; }
- (BOOL)isEqual:(id)o { return o == self || ([o isKindOfClass:[NSTextRange class]] && [self isEqualToTextRange:o]); }
- (NSUInteger)hash { return [(id)_location hash] * 31 + [(id)_endLocation hash]; }
- (BOOL)containsLocation:(id<NSTextLocation>)location { return [_location compare:location] != NSOrderedDescending && [location compare:_endLocation] == NSOrderedAscending; }
- (BOOL)containsRange:(NSTextRange *)r {
    if (r.empty) {      /* an empty range is in one that holds its location; not at the end, unless both are empty there */
        return [self containsLocation:r.location] || (self.empty && [_location compare:r.location] == NSOrderedSame);
    }
    return [_location compare:r.location] != NSOrderedDescending && [r.endLocation compare:_endLocation] != NSOrderedDescending;
}
- (BOOL)intersectsWithTextRange:(NSTextRange *)r { return !self.empty && !r.empty && [_location compare:r.endLocation] == NSOrderedAscending && [r.location compare:_endLocation] == NSOrderedAscending; }
- (instancetype)textRangeByIntersectingWithTextRange:(NSTextRange *)r {
    id<NSTextLocation> a = [_location compare:r.location] == NSOrderedAscending ? r.location : _location;
    id<NSTextLocation> b = [_endLocation compare:r.endLocation] == NSOrderedDescending ? r.endLocation : _endLocation;
    if ([a compare:b] != NSOrderedAscending) return nil;
    return [[NSTextRange alloc] initWithLocation:a endLocation:b];
}
- (instancetype)textRangeByFormingUnionWithTextRange:(NSTextRange *)r {
    id<NSTextLocation> a = [_location compare:r.location] == NSOrderedDescending ? r.location : _location;
    id<NSTextLocation> b = [_endLocation compare:r.endLocation] == NSOrderedAscending ? r.endLocation : _endLocation;
    return [[NSTextRange alloc] initWithLocation:a endLocation:b];
}
- (NSString *)description { return [NSString stringWithFormat:@"%@...%@", _location, _endLocation]; }
@end
