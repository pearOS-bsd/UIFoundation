/* NSTextTable.m -- our NSTextTable (UIFoundation), BSD-2-Clause.  Seen in Apple's class: an algorithm other than 0 or 1 becomes 0; the flags are archived as NSTableFlags (collapses 1, hides 2, fixed layout 4) with NSNumCols, both always. */
#import "NSTextTable.h"

@implementation NSTextTable {
    NSUInteger _columns;
    NSTextTableLayoutAlgorithm _algorithm;
    BOOL _collapses, _hides;
}
+ (BOOL)supportsSecureCoding { return YES; }
- (NSUInteger)numberOfColumns { return _columns; }
- (void)setNumberOfColumns:(NSUInteger)n { _columns = n; }
- (NSTextTableLayoutAlgorithm)layoutAlgorithm { return _algorithm; }
- (void)setLayoutAlgorithm:(NSTextTableLayoutAlgorithm)a { _algorithm = a == NSTextTableFixedLayoutAlgorithm ? a : NSTextTableAutomaticLayoutAlgorithm; }
- (BOOL)collapsesBorders { return _collapses; }
- (void)setCollapsesBorders:(BOOL)b { _collapses = b; }
- (BOOL)hidesEmptyCells { return _hides; }
- (void)setHidesEmptyCells:(BOOL)b { _hides = b; }

- (id)copyWithZone:(NSZone *)zone
{
    NSTextTable *c = [super copyWithZone:zone];
    c->_columns = _columns; c->_algorithm = _algorithm; c->_collapses = _collapses; c->_hides = _hides;
    return c;
}

- (void)encodeWithCoder:(NSCoder *)c
{
    [super encodeWithCoder:c];
    [c encodeInteger:_columns forKey:@"NSNumCols"];
    [c encodeInteger:(_collapses ? 1 : 0) | (_hides ? 2 : 0) | (_algorithm == NSTextTableFixedLayoutAlgorithm ? 4 : 0) forKey:@"NSTableFlags"];
}

- (instancetype)initWithCoder:(NSCoder *)c
{
    self = [super initWithCoder:c];
    if (self) { _columns = [c decodeIntegerForKey:@"NSNumCols"]; NSInteger f = [c decodeIntegerForKey:@"NSTableFlags"]; _collapses = f & 1; _hides = f & 2; _algorithm = (f & 4) ? NSTextTableFixedLayoutAlgorithm : NSTextTableAutomaticLayoutAlgorithm; }
    return self;
}
@end
