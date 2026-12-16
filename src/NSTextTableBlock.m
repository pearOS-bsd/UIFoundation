/* NSTextTableBlock.m -- our NSTextTableBlock (UIFoundation), BSD-2-Clause.  Seen in Apple's class: -init raises NSInternalInconsistencyException; archive keys NSTable, NSRowNum, NSRowSpan, NSColNum, NSColSpan, all always. */
#import "NSTextTableBlock.h"
#import "NSTextTable.h"

@implementation NSTextTableBlock {
    NSTextTable *_table;
    NSInteger _row, _rowSpan, _col, _colSpan;
}
+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)init { [NSException raise:NSInternalInconsistencyException format:@"-[NSTextTableBlock init]: use initWithTable:startingRow:rowSpan:startingColumn:columnSpan:"]; return nil; }

- (instancetype)initWithTable:(NSTextTable *)table startingRow:(NSInteger)row rowSpan:(NSInteger)rowSpan startingColumn:(NSInteger)col columnSpan:(NSInteger)colSpan
{
    self = [super init];
    if (self) { _table = table; _row = row; _rowSpan = rowSpan; _col = col; _colSpan = colSpan; }
    return self;
}
- (NSTextTable *)table { return _table; }
- (NSInteger)startingRow { return _row; }
- (NSInteger)rowSpan { return _rowSpan; }
- (NSInteger)startingColumn { return _col; }
- (NSInteger)columnSpan { return _colSpan; }

- (id)copyWithZone:(NSZone *)zone
{
    NSTextTableBlock *c = [super copyWithZone:zone];
    c->_table = _table; c->_row = _row; c->_rowSpan = _rowSpan; c->_col = _col; c->_colSpan = _colSpan;
    return c;
}

- (void)encodeWithCoder:(NSCoder *)c
{
    [super encodeWithCoder:c];
    [c encodeObject:_table forKey:@"NSTable"];
    [c encodeInteger:_row forKey:@"NSRowNum"]; [c encodeInteger:_rowSpan forKey:@"NSRowSpan"]; [c encodeInteger:_col forKey:@"NSColNum"]; [c encodeInteger:_colSpan forKey:@"NSColSpan"];
}

- (instancetype)initWithCoder:(NSCoder *)c
{
    self = [super initWithCoder:c];
    if (self) { _table = [c decodeObjectOfClass:[NSTextTable class] forKey:@"NSTable"]; _row = [c decodeIntegerForKey:@"NSRowNum"]; _rowSpan = [c decodeIntegerForKey:@"NSRowSpan"]; _col = [c decodeIntegerForKey:@"NSColNum"]; _colSpan = [c decodeIntegerForKey:@"NSColSpan"]; }
    return self;
}
@end
