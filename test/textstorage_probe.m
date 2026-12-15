/* The same program against Apple's NSTextStorage (-DAPPLE_APPKIT, linked with AppKit) and ours (src/NSTextStorage.m, Foundation only).
 * It prints what the program can see: classes, the order and arguments of delegate calls, notifications and layout manager calls, the edited state, attributes after fixing, exceptions.  No pointers, so the two outputs can be diffed. */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#ifdef APPLE_APPKIT
#import <AppKit/AppKit.h>
#else
#import "../src/NSTextStorage.h"
#endif

#ifndef APPLE_APPKIT
/* a stand-in for the font class when our storage runs without the rest of the text system (the default font of Apple is Helvetica 12) */
@interface NSFont : NSObject <NSSecureCoding> { NSString *n; CGFloat s; }
+ (instancetype)fontWithName:(NSString *)n size:(CGFloat)s;
- (NSString *)fontName; - (CGFloat)pointSize;
@end
@implementation NSFont
+ (instancetype)fontWithName:(NSString *)n size:(CGFloat)s { NSFont *f = [NSFont new]; f->n = n; f->s = s; return f; }
- (NSString *)fontName { return n; } - (CGFloat)pointSize { return s; }
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)c { [c encodeObject:n forKey:@"NSName"]; [c encodeDouble:s forKey:@"NSSize"]; [c encodeInt:0 forKey:@"NSfFlags"]; }
- (instancetype)initWithCoder:(NSCoder *)c { n = [c decodeObjectOfClass:[NSString class] forKey:@"NSName"]; s = [c decodeDoubleForKey:@"NSSize"]; return self; }
@end
#endif
static NSMutableString *Log;
static void L(NSString *fmt, ...) { va_list ap; va_start(ap, fmt); NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap]; va_end(ap); [Log appendFormat:@"%@\n", s]; printf("%s\n", s.UTF8String); }

/* a layout manager of our own: both implementations talk to anything that answers the NSTextStorageObserving-like calls of a layout manager */
@interface ProbeLM : NSObject { @public NSTextStorage *ts; NSString *tag; }
@end
@implementation ProbeLM
- (BOOL)allowsOriginalFontMetricsOverride { return NO; }
- (NSTextStorage *)textStorage { return ts; }
- (void)setTextStorage:(NSTextStorage *)t { L(@"  lm %@ setTextStorage:%@", tag, t ? @"set" : @"nil"); ts = t; }
- (void)replaceTextStorage:(NSTextStorage *)t { L(@"  lm %@ replaceTextStorage:", tag); ts = t; }
- (void)processEditingForTextStorage:(NSTextStorage *)t edited:(NSUInteger)mask range:(NSRange)r changeInLength:(NSInteger)d invalidatedRange:(NSRange)inv
{ L(@"  lm %@ processEditing mask=%lu range=%@ delta=%ld invalidated=%@", tag, (unsigned long)mask, NSStringFromRange(r), (long)d, NSStringFromRange(inv)); }
@end

@interface Del : NSObject <NSTextStorageDelegate> { @public int mode; }
@end
@implementation Del
- (void)textStorage:(NSTextStorage *)ts willProcessEditing:(NSTextStorageEditActions)m range:(NSRange)r changeInLength:(NSInteger)d
{ L(@"  delegate will mask=%lu range=%@ delta=%ld | ts editedMask=%lu editedRange=%@ change=%ld", (unsigned long)m, NSStringFromRange(r), (long)d, (unsigned long)ts.editedMask, NSStringFromRange(ts.editedRange), (long)ts.changeInLength);
  if (mode == 1) { [ts addAttribute:@"fromDelegate" value:@1 range:NSMakeRange(0, 1)]; L(@"  delegate added attribute: editedMask=%lu editedRange=%@", (unsigned long)ts.editedMask, NSStringFromRange(ts.editedRange)); }
  if (mode == 2) { [ts replaceCharactersInRange:NSMakeRange(0, 0) withString:@">"]; L(@"  delegate inserted: editedMask=%lu editedRange=%@ change=%ld", (unsigned long)ts.editedMask, NSStringFromRange(ts.editedRange), (long)ts.changeInLength); }
}
- (void)textStorage:(NSTextStorage *)ts didProcessEditing:(NSTextStorageEditActions)m range:(NSRange)r changeInLength:(NSInteger)d
{ L(@"  delegate did mask=%lu range=%@ delta=%ld | ts editedMask=%lu editedRange=%@ change=%ld", (unsigned long)m, NSStringFromRange(r), (long)d, (unsigned long)ts.editedMask, NSStringFromRange(ts.editedRange), (long)ts.changeInLength); }
@end

static NSString *Attrs(NSTextStorage *ts) {
    NSMutableString *o = [NSMutableString string]; NSUInteger i = 0;
    while (i < ts.length) { NSRange r; NSDictionary *a = [ts attributesAtIndex:i effectiveRange:&r];
        NSArray *k = [[a allKeys] sortedArrayUsingSelector:@selector(compare:)];
        [o appendFormat:@"%@%@", NSStringFromRange(r), k]; i = NSMaxRange(r); }
    return [o stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
}
static void State(NSString *what, NSTextStorage *ts) { L(@"%@ -> \"%@\" len=%lu attrs=%@ | editedMask=%lu editedRange=%@ change=%ld", what, ts.string, (unsigned long)ts.length, Attrs(ts), (unsigned long)ts.editedMask, NSStringFromRange(ts.editedRange), (long)ts.changeInLength); }
static void Try(NSString *what, void (^b)(void)) { @try { b(); } @catch (NSException *e) { L(@"%@ raised %@", what, e.name); } }

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        Log = [NSMutableString string];
        L(@"== classes");
        NSTextStorage *a = [[NSTextStorage alloc] init];
        L(@"class of alloc/init: %@ | super chain: %@ > %@ > %@", NSStringFromClass([a class]), NSStringFromClass(class_getSuperclass([a class])), NSStringFromClass(class_getSuperclass(class_getSuperclass([a class]))), NSStringFromClass(class_getSuperclass(class_getSuperclass(class_getSuperclass([a class])))));
        L(@"NSTextStorage superclass: %@ ; kind of NSMutableAttributedString: %d ; conforms NSSecureCoding: %d ; supportsSecureCoding: %d", NSStringFromClass([NSTextStorage superclass]), [a isKindOfClass:[NSMutableAttributedString class]], [a conformsToProtocol:@protocol(NSSecureCoding)], (int)[NSTextStorage supportsSecureCoding]);
        L(@"new: %@ ; initWithString: %@ ; initWithString:attributes: %@ ; initWithAttributedString: %@", NSStringFromClass([[NSTextStorage new] class]), NSStringFromClass([[[NSTextStorage alloc] initWithString:@"x"] class]), NSStringFromClass([[[NSTextStorage alloc] initWithString:@"x" attributes:@{@"k":@1}] class]), NSStringFromClass([[[NSTextStorage alloc] initWithAttributedString:[[NSAttributedString alloc] initWithString:@"x"]] class]));
        L(@"empty: len=%lu string=\"%@\" editedMask=%lu editedRange=%@ change=%ld delegate=%@ layoutManagers=%lu fixesAttributesLazily=%d", (unsigned long)a.length, a.string, (unsigned long)a.editedMask, NSStringFromRange(a.editedRange), (long)a.changeInLength, a.delegate, (unsigned long)a.layoutManagers.count, (int)a.fixesAttributesLazily);
        L(@"constants: attrs=%lu chars=%lu will=%@ did=%@", (unsigned long)NSTextStorageEditedAttributes, (unsigned long)NSTextStorageEditedCharacters, NSTextStorageWillProcessEditingNotification, NSTextStorageDidProcessEditingNotification);
        L(@"copy: %@ mutableCopy: %@", NSStringFromClass([[[[NSTextStorage alloc] initWithString:@"x"] copy] class]), NSStringFromClass([[[[NSTextStorage alloc] initWithString:@"x"] mutableCopy] class]));
        L(@"substring class: %@ ; attributedSubstring is NSTextStorage: %d", NSStringFromClass([[[[NSTextStorage alloc] initWithString:@"hello"] attributedSubstringFromRange:NSMakeRange(1, 2)] class]), [[[[NSTextStorage alloc] initWithString:@"hello"] attributedSubstringFromRange:NSMakeRange(1, 2)] isKindOfClass:[NSTextStorage class]]);

        L(@"== notifications and delegate, outside an editing group");
        NSTextStorage *ts = [[NSTextStorage alloc] initWithString:@"hello world"];
        Del *d = [Del new]; ts.delegate = d;
        L(@"delegate set: %d", ts.delegate == d);
        NSMutableArray *notes = [NSMutableArray array];
        id o1 = [[NSNotificationCenter defaultCenter] addObserverForName:NSTextStorageWillProcessEditingNotification object:ts queue:nil usingBlock:^(NSNotification *n) { L(@"  notification will (object is storage: %d) userInfo=%@", n.object == ts, n.userInfo); }];
        id o2 = [[NSNotificationCenter defaultCenter] addObserverForName:NSTextStorageDidProcessEditingNotification object:ts queue:nil usingBlock:^(NSNotification *n) { L(@"  notification did (object is storage: %d) userInfo=%@", n.object == ts, n.userInfo); }];
        (void)notes;
        L(@"-- replaceCharactersInRange:withString: (6,5) \"there\""); [ts replaceCharactersInRange:NSMakeRange(6, 5) withString:@"there"]; State(@"after", ts);
        L(@"-- replace (0,0) \"oh \""); [ts replaceCharactersInRange:NSMakeRange(0, 0) withString:@"oh "]; State(@"after", ts);
        L(@"-- delete (0,3)"); [ts deleteCharactersInRange:NSMakeRange(0, 3)]; State(@"after", ts);
        L(@"-- addAttribute k (0,5)"); [ts addAttribute:@"k" value:@1 range:NSMakeRange(0, 5)]; State(@"after", ts);
        L(@"-- addAttributes (2,3)"); [ts addAttributes:@{@"j":@2} range:NSMakeRange(2, 3)]; State(@"after", ts);
        L(@"-- removeAttribute k (0,2)"); [ts removeAttribute:@"k" range:NSMakeRange(0, 2)]; State(@"after", ts);
        L(@"-- setAttributes (1,2)"); [ts setAttributes:@{@"z":@3} range:NSMakeRange(1, 2)]; State(@"after", ts);
        L(@"-- replaceCharactersInRange:withAttributedString:"); [ts replaceCharactersInRange:NSMakeRange(0, 1) withAttributedString:[[NSAttributedString alloc] initWithString:@"HH" attributes:@{@"q":@4}]]; State(@"after", ts);
        L(@"-- appendAttributedString"); [ts appendAttributedString:[[NSAttributedString alloc] initWithString:@"!"]]; State(@"after", ts);
        L(@"-- insertAttributedString at 0"); [ts insertAttributedString:[[NSAttributedString alloc] initWithString:@"<"] atIndex:0]; State(@"after", ts);
        L(@"-- setAttributedString"); [ts setAttributedString:[[NSAttributedString alloc] initWithString:@"fresh" attributes:@{@"s":@5}]]; State(@"after", ts);
        L(@"-- mutableString replace"); [[ts mutableString] appendString:@"?"]; State(@"after", ts);
        L(@"-- setAttributes with the same values"); [ts setAttributes:@{@"s":@5} range:NSMakeRange(0, 5)]; State(@"after", ts);
        L(@"-- replace with the same string"); [ts replaceCharactersInRange:NSMakeRange(0, 5) withString:@"fresh"]; State(@"after", ts);
        L(@"-- zero-length attribute change"); [ts addAttribute:@"e" value:@1 range:NSMakeRange(2, 0)]; State(@"after", ts);

        L(@"== beginEditing / endEditing");
        [ts setAttributedString:[[NSAttributedString alloc] initWithString:@"0123456789"]];
        L(@"-- one group: replace (2,2) \"ab\" then (8,1) \"XYZ\" then attribute (0,3)");
        [ts beginEditing];
        L(@"  inside: editedMask=%lu", (unsigned long)ts.editedMask);
        [ts replaceCharactersInRange:NSMakeRange(2, 2) withString:@"ab"]; State(@"  step1", ts);
        [ts replaceCharactersInRange:NSMakeRange(8, 1) withString:@"XYZ"]; State(@"  step2", ts);
        [ts addAttribute:@"g" value:@1 range:NSMakeRange(0, 3)]; State(@"  step3", ts);
        [ts endEditing]; State(@"after endEditing", ts);
        L(@"-- nested groups");
        [ts beginEditing]; [ts beginEditing]; [ts replaceCharactersInRange:NSMakeRange(0, 1) withString:@"n"]; [ts endEditing]; L(@"  after inner end"); [ts endEditing]; State(@"after outer end", ts);
        L(@"-- unbalanced endEditing"); Try(@"endEditing", ^{ [ts endEditing]; }); State(@"after", ts);
        L(@"-- edited:range:changeInLength: by hand, no group"); [ts edited:NSTextStorageEditedCharacters range:NSMakeRange(1, 2) changeInLength:0]; State(@"after", ts);
        L(@"-- edited:range:changeInLength: in group x2"); [ts beginEditing]; [ts edited:NSTextStorageEditedAttributes range:NSMakeRange(4, 3) changeInLength:0]; State(@"  a", ts); [ts edited:NSTextStorageEditedCharacters range:NSMakeRange(2, 5) changeInLength:-2]; State(@"  b", ts); [ts edited:NSTextStorageEditedCharacters range:NSMakeRange(10, 1) changeInLength:1]; State(@"  c", ts); [ts endEditing];
        L(@"-- processEditing directly"); [ts processEditing]; State(@"after", ts);
        L(@"-- ranges out of bounds"); Try(@"replace", ^{ [ts replaceCharactersInRange:NSMakeRange(100, 1) withString:@"x"]; }); Try(@"attributes", ^{ (void)[ts attributesAtIndex:1000 effectiveRange:NULL]; }); Try(@"addAttribute", ^{ [ts addAttribute:@"k" value:@1 range:NSMakeRange(100, 1)]; }); State(@"after", ts);
        Try(@"nil string", ^{ [ts replaceCharactersInRange:NSMakeRange(0, 0) withString:nil]; });


        L(@"== merging of edited ranges (previous edit, new edit -> editedMask editedRange change)");
        { int P[][3] = {{10,5,0},{10,5,2},{10,5,-2},{10,0,-3}};
          int N[][3] = {{2,3,0},{2,3,2},{2,3,-2},{20,3,0},{20,3,2},{20,3,-2},{12,5,0},{12,5,3},{12,5,-3},{8,10,0},{8,10,-4},{10,5,2},{10,0,-3},{11,2,1},{10,5,-2},{0,0,0},{10,0,0},{30,1,1}};
          for (int i = 0; i < 4; i++) for (int j = 0; j < 18; j++) { if (i == 3 && j == 12) continue;
            NSTextStorage *g2 = [[NSTextStorage alloc] initWithString:[@"" stringByPaddingToLength:60 withString:@"abcdefghij" startingAtIndex:0]];
            [g2 beginEditing]; [g2 edited:NSTextStorageEditedCharacters range:NSMakeRange(P[i][0], P[i][1]) changeInLength:P[i][2]];
            [g2 edited:NSTextStorageEditedAttributes range:NSMakeRange(N[j][0], N[j][1]) changeInLength:N[j][2]];
            L(@"prev {%d,%d}%+d new {%d,%d}%+d -> mask=%lu range=%@ change=%ld", P[i][0], P[i][1], P[i][2], N[j][0], N[j][1], N[j][2], (unsigned long)g2.editedMask, NSStringFromRange(g2.editedRange), (long)g2.changeInLength);
            [g2 endEditing]; } }
        L(@"== which edits count as attribute edits too");
        { NSTextStorage *g3;
          g3 = [[NSTextStorage alloc] initWithString:@"abcdefghij"]; [g3 beginEditing]; [g3 deleteCharactersInRange:NSMakeRange(3, 2)]; L(@"delete middle: mask=%lu range=%@ change=%ld", (unsigned long)g3.editedMask, NSStringFromRange(g3.editedRange), (long)g3.changeInLength); [g3 endEditing];
          g3 = [[NSTextStorage alloc] initWithString:@"abcdefghij"]; [g3 beginEditing]; [g3 replaceCharactersInRange:NSMakeRange(3, 2) withString:@"x"]; L(@"shrink: mask=%lu range=%@ change=%ld", (unsigned long)g3.editedMask, NSStringFromRange(g3.editedRange), (long)g3.changeInLength); [g3 endEditing];
          g3 = [[NSTextStorage alloc] initWithString:@"abcdefghij"]; [g3 beginEditing]; [g3 replaceCharactersInRange:NSMakeRange(3, 2) withString:@"xyz"]; L(@"grow: mask=%lu range=%@ change=%ld", (unsigned long)g3.editedMask, NSStringFromRange(g3.editedRange), (long)g3.changeInLength); [g3 endEditing];
          g3 = [[NSTextStorage alloc] initWithString:@"abcdefghij"]; [g3 beginEditing]; [g3 replaceCharactersInRange:NSMakeRange(3, 0) withString:@""]; L(@"empty into empty: mask=%lu range=%@ change=%ld", (unsigned long)g3.editedMask, NSStringFromRange(g3.editedRange), (long)g3.changeInLength); [g3 endEditing];
          g3 = [[NSTextStorage alloc] initWithString:@"abcdefghij"]; [g3 beginEditing]; [g3 replaceCharactersInRange:NSMakeRange(3, 2) withAttributedString:[[NSAttributedString alloc] initWithString:@""]]; L(@"attributed empty: mask=%lu range=%@ change=%ld", (unsigned long)g3.editedMask, NSStringFromRange(g3.editedRange), (long)g3.changeInLength); [g3 endEditing];
          g3 = [[NSTextStorage alloc] initWithString:@"abcdefghij"]; [g3 beginEditing]; [g3 replaceCharactersInRange:NSMakeRange(3, 2) withAttributedString:[[NSAttributedString alloc] initWithString:@"QQ"]]; L(@"attributed same len: mask=%lu range=%@ change=%ld", (unsigned long)g3.editedMask, NSStringFromRange(g3.editedRange), (long)g3.changeInLength); [g3 endEditing];
          g3 = [[NSTextStorage alloc] initWithString:@"abcdefghij"]; [g3 beginEditing]; [g3 replaceCharactersInRange:NSMakeRange(0, 10) withString:@""]; L(@"delete all: mask=%lu range=%@ change=%ld len=%lu", (unsigned long)g3.editedMask, NSStringFromRange(g3.editedRange), (long)g3.changeInLength, (unsigned long)g3.length); [g3 endEditing];
          g3 = [[NSTextStorage alloc] initWithString:@"abcdefghij"]; [g3 beginEditing]; [g3 setAttributes:@{@"a":@1} range:NSMakeRange(3, 0)]; L(@"zero-length setAttributes: mask=%lu range=%@", (unsigned long)g3.editedMask, NSStringFromRange(g3.editedRange)); [g3 endEditing];
          g3 = [[NSTextStorage alloc] initWithString:@"abcdefghij"]; [g3 beginEditing]; [g3 edited:NSTextStorageEditedCharacters range:NSMakeRange(3, 0) changeInLength:-1]; L(@"by hand chars (3,0)-1: mask=%lu range=%@ change=%ld", (unsigned long)g3.editedMask, NSStringFromRange(g3.editedRange), (long)g3.changeInLength);
          g3 = [[NSTextStorage alloc] initWithString:@"abcdefghij"]; [g3 beginEditing]; [g3 edited:0 range:NSMakeRange(3, 2) changeInLength:0]; L(@"by hand mask 0: mask=%lu range=%@", (unsigned long)g3.editedMask, NSStringFromRange(g3.editedRange)); [g3 endEditing]; }
        L(@"== font fix");
        { NSTextStorage *f2 = [[NSTextStorage alloc] initWithString:@"font"]; id fnt = [f2 attribute:@"NSFont" atIndex:0 effectiveRange:NULL];
          L(@"fresh font present: %d ; after ensure: ", fnt != nil); [f2 ensureAttributesAreFixedInRange:NSMakeRange(0, 4)]; fnt = [f2 attribute:@"NSFont" atIndex:0 effectiveRange:NULL];
          L(@"font name=%@ size=%@", [fnt valueForKey:@"fontName"], [fnt valueForKey:@"pointSize"]);
          L(@"fixesAttributesLazily=%d ensuresFixingAttributes=%d ensuresFixingFontAttributes=%d", (int)f2.fixesAttributesLazily, (int)[[f2 valueForKey:@"ensuresFixingAttributes"] boolValue], (int)[[f2 valueForKey:@"ensuresFixingFontAttributes"] boolValue]);
          NSTextStorage *f3 = [[NSTextStorage alloc] initWithString:@"x" attributes:@{@"NSFont":fnt, @"NSParagraphStyle":@"bad"}]; L(@"explicit attrs kept: %@", Attrs(f3)); [f3 fixAttributesInRange:NSMakeRange(0, 1)]; L(@"after fixAttributesInRange: %@", Attrs(f3)); }

        L(@"== delegate that edits during willProcess");
        [ts setAttributedString:[[NSAttributedString alloc] initWithString:@"abc"]];
        d->mode = 1; L(@"-- mode attribute"); [ts replaceCharactersInRange:NSMakeRange(1, 1) withString:@"BB"]; State(@"after", ts);
        d->mode = 2; L(@"-- mode insert"); [ts addAttribute:@"w" value:@1 range:NSMakeRange(0, 2)]; State(@"after", ts);
        d->mode = 0;
        [[NSNotificationCenter defaultCenter] removeObserver:o1]; [[NSNotificationCenter defaultCenter] removeObserver:o2];
        ts.delegate = nil; L(@"delegate cleared: %d", ts.delegate == nil);

        L(@"== layout managers");
        [ts setAttributedString:[[NSAttributedString alloc] initWithString:@"abcdef"]];
        ProbeLM *m1 = [ProbeLM new]; m1->tag = @"m1"; ProbeLM *m2 = [ProbeLM new]; m2->tag = @"m2";
        L(@"-- add m1"); Try(@"add", ^{ [ts addLayoutManager:m1]; }); L(@"count=%lu m1.textStorage is ts: %d", (unsigned long)ts.layoutManagers.count, m1->ts == ts);
        L(@"-- add m1 again"); Try(@"add", ^{ [ts addLayoutManager:m1]; }); L(@"count=%lu", (unsigned long)ts.layoutManagers.count);
        L(@"-- add m2"); Try(@"add", ^{ [ts addLayoutManager:m2]; }); L(@"count=%lu order=%@", (unsigned long)ts.layoutManagers.count, [[ts.layoutManagers valueForKey:@"tag"] componentsJoinedByString:@","]);
        L(@"-- edit"); [ts replaceCharactersInRange:NSMakeRange(2, 2) withString:@"XXXX"]; State(@"after", ts);
        L(@"-- attribute edit"); [ts addAttribute:@"k" value:@1 range:NSMakeRange(0, 6)]; State(@"after", ts);
        L(@"-- group edit"); [ts beginEditing]; [ts replaceCharactersInRange:NSMakeRange(0, 1) withString:@"-"]; [ts replaceCharactersInRange:NSMakeRange(5, 2) withString:@""]; [ts endEditing];
        L(@"-- remove m1"); Try(@"remove", ^{ [ts removeLayoutManager:m1]; }); L(@"count=%lu m1.textStorage is nil: %d", (unsigned long)ts.layoutManagers.count, m1->ts == nil);
        L(@"-- edit"); [ts replaceCharactersInRange:NSMakeRange(0, 1) withString:@"+"];
        L(@"-- remove m1 again"); Try(@"remove", ^{ [ts removeLayoutManager:m1]; }); L(@"count=%lu", (unsigned long)ts.layoutManagers.count);

        L(@"== fixing attributes");
        NSTextStorage *f = [[NSTextStorage alloc] initWithString:@"plain"];
        L(@"fresh: attrs=%@", Attrs(f)); [f ensureAttributesAreFixedInRange:NSMakeRange(0, 5)]; L(@"after ensure: attrs=%@", Attrs(f));
        [f fixAttributesInRange:NSMakeRange(0, 5)]; L(@"after fixAttributesInRange: attrs=%@ editedMask=%lu", Attrs(f), (unsigned long)f.editedMask);
        [f invalidateAttributesInRange:NSMakeRange(0, 5)]; L(@"after invalidate: attrs=%@", Attrs(f));
        [f replaceCharactersInRange:NSMakeRange(5, 0) withString:@" text"]; L(@"after edit: attrs=%@", Attrs(f));
        L(@"-- attributes with a paragraph style but no font"); NSTextStorage *g = [[NSTextStorage alloc] initWithString:@"abc" attributes:@{@"NSParagraphStyle":@"notastyle"}]; L(@"attrs=%@", Attrs(g));
        L(@"== coding");
        Try(@"archive", ^{ NSData *dd = [NSKeyedArchiver archivedDataWithRootObject:[[NSTextStorage alloc] initWithString:@"arch" attributes:@{@"k":@1}] requiringSecureCoding:NO error:NULL]; NSError *err = nil; NSTextStorage *back = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSTextStorage class] fromData:dd error:&err]; if (err) L(@"unarchive error %@", err); L(@"round trip: %@ \"%@\" attrs=%@", NSStringFromClass([back class]), back.string, Attrs(back)); });
        Try(@"archive keys", ^{ NSData *dd = [NSKeyedArchiver archivedDataWithRootObject:[[NSTextStorage alloc] initWithString:@"arch"] requiringSecureCoding:NO error:NULL];
            NSDictionary *pl = [NSPropertyListSerialization propertyListWithData:dd options:0 format:NULL error:NULL]; NSArray *objs = pl[@"$objects"];
            for (id o in objs) { if ([o isKindOfClass:[NSDictionary class]]) { if (o[@"$classname"]) L(@"archived class %@ chain %@", o[@"$classname"], o[@"$classes"]); else L(@"archived dict keys %@", [[o allKeys] sortedArrayUsingSelector:@selector(compare:)]); } else if ([o isKindOfClass:[NSString class]]) L(@"archived string %@", o); } });
        L(@"== equality");
        L(@"isEqualToAttributedString: %d  isEqual vs plain attributed: %d", [[[NSTextStorage alloc] initWithString:@"x"] isEqualToAttributedString:[[NSAttributedString alloc] initWithString:@"x"]], [[[NSTextStorage alloc] initWithString:@"x"] isEqual:[[NSAttributedString alloc] initWithString:@"x"]]);
    }
    return 0;
}
