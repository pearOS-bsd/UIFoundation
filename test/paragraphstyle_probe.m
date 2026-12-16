/* NSParagraphStyle, NSMutableParagraphStyle, NSTextTab: the same program against Apple's classes (-DAPPLE_APPKIT, linked with AppKit) and ours (src/NSParagraphStyle.m, src/NSTextTab.m, Foundation only).
 * It prints what a program can see: defaults, what the setters keep, copies, equality, description, coding keys, exceptions. */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#ifdef APPLE_APPKIT
#import <AppKit/AppKit.h>
#else
#import "../src/NSParagraphStyle.h"
#import "../src/NSTextTab.h"
#endif

static void L(NSString *fmt, ...) { va_list ap; va_start(ap, fmt); NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap]; va_end(ap); printf("%s\n", s.UTF8String); }
static void Try(NSString *what, void (^b)(void)) { @try { b(); } @catch (NSException *e) { L(@"%@ raised %@", what, e.name); } }
static NSString *Mask(NSString *s) { return [s stringByReplacingOccurrencesOfString:@"0x[0-9a-f]+" withString:@"0xPTR" options:NSRegularExpressionSearch range:NSMakeRange(0, s.length)]; }
static NSString *Tab(NSTextTab *t) { return [NSString stringWithFormat:@"{%ld %g %@}", (long)t.alignment, t.location, [[t.options allKeys] sortedArrayUsingSelector:@selector(compare:)]]; }
static NSString *Tabs(NSArray *a) { NSMutableArray *o = [NSMutableArray array]; for (id t in a) [o addObject:[t isKindOfClass:[NSTextTab class]] ? Tab(t) : NSStringFromClass([t class])]; return [o componentsJoinedByString:@" "]; }
static NSArray *Props(void) { return @[@"alignment", @"lineBreakMode", @"baseWritingDirection", @"lineSpacing", @"paragraphSpacing", @"paragraphSpacingBefore", @"headIndent", @"tailIndent", @"firstLineHeadIndent", @"minimumLineHeight", @"maximumLineHeight", @"lineHeightMultiple", @"hyphenationFactor", @"defaultTabInterval", @"allowsDefaultTighteningForTruncation", @"tighteningFactorForTruncation", @"lineBreakStrategy", @"usesDefaultHyphenation", @"headerLevel", @"textLists", @"textBlocks", @"allowsHangingPunctuation", @"listIntentOrdinal", @"codeBlockIntentLanguageHint"]; }
static void Dump(NSString *tag, NSParagraphStyle *p)
{
    NSMutableString *o = [NSMutableString stringWithFormat:@"%@ [%@]:", tag, NSStringFromClass([p class])];
    for (NSString *k in Props()) { @try { id v = [p valueForKey:k]; [o appendFormat:@" %@=%@", k, [v isKindOfClass:[NSArray class]] ? [NSString stringWithFormat:@"array(%lu)", (unsigned long)[v count]] : v]; } @catch (NSException *e) { [o appendFormat:@" %@=n/a", k]; } }
    L(@"%@", o); L(@"  tabStops(%lu): %@", (unsigned long)p.tabStops.count, Tabs(p.tabStops));
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        L(@"== defaults");
        NSParagraphStyle *d = [NSParagraphStyle defaultParagraphStyle];
        Dump(@"default", d);
        L(@"default is the same object twice: %d ; class %@ ; super %@", [NSParagraphStyle defaultParagraphStyle] == d, NSStringFromClass([d class]), NSStringFromClass([NSParagraphStyle superclass]));
        Dump(@"new NSParagraphStyle", [[NSParagraphStyle alloc] init]);
        Dump(@"new NSMutableParagraphStyle", [[NSMutableParagraphStyle alloc] init]);
        L(@"mutable super %@ ; copy of default %@ ; mutableCopy %@ ; copy of mutable %@ ; mutableCopy of mutable %@", NSStringFromClass([NSMutableParagraphStyle superclass]), NSStringFromClass([[d copy] class]), NSStringFromClass([[d mutableCopy] class]), NSStringFromClass([[[NSMutableParagraphStyle new] copy] class]), NSStringFromClass([[[NSMutableParagraphStyle new] mutableCopy] class]));
        L(@"protocols: copying=%d mutableCopying=%d secureCoding=%d coding=%d supportsSecureCoding=%d", [d conformsToProtocol:@protocol(NSCopying)], [d conformsToProtocol:@protocol(NSMutableCopying)], [d conformsToProtocol:@protocol(NSSecureCoding)], [d conformsToProtocol:@protocol(NSCoding)], (int)[NSParagraphStyle supportsSecureCoding]);
        L(@"writing direction for languages: en=%ld ar=%ld he=%ld fa=%ld nil=%ld zz=%ld", (long)[NSParagraphStyle defaultWritingDirectionForLanguage:@"en"], (long)[NSParagraphStyle defaultWritingDirectionForLanguage:@"ar"], (long)[NSParagraphStyle defaultWritingDirectionForLanguage:@"he"], (long)[NSParagraphStyle defaultWritingDirectionForLanguage:@"fa"], (long)[NSParagraphStyle defaultWritingDirectionForLanguage:nil], (long)[NSParagraphStyle defaultWritingDirectionForLanguage:@"zz"]);
        L(@"constants: left=%ld right=%ld center=%ld justified=%ld natural=%ld ; wrap=%ld char=%ld clip=%ld head=%ld tail=%ld middle=%ld ; dir ltr=%ld rtl=%ld natural=%ld", (long)NSTextAlignmentLeft, (long)NSTextAlignmentRight, (long)NSTextAlignmentCenter, (long)NSTextAlignmentJustified, (long)NSTextAlignmentNatural, (long)NSLineBreakByWordWrapping, (long)NSLineBreakByCharWrapping, (long)NSLineBreakByClipping, (long)NSLineBreakByTruncatingHead, (long)NSLineBreakByTruncatingTail, (long)NSLineBreakByTruncatingMiddle, (long)NSWritingDirectionLeftToRight, (long)NSWritingDirectionRightToLeft, (long)NSWritingDirectionNatural);

        L(@"== what the setters keep");
        NSMutableParagraphStyle *m = [NSMutableParagraphStyle new];
        double vals[] = {-3, 0, 2.5, 1e9};
        NSArray *dprops = @[@"lineSpacing", @"paragraphSpacing", @"paragraphSpacingBefore", @"headIndent", @"tailIndent", @"firstLineHeadIndent", @"minimumLineHeight", @"maximumLineHeight", @"lineHeightMultiple", @"defaultTabInterval"];
        for (NSString *k in dprops) { NSMutableString *o = [NSMutableString stringWithFormat:@"%@:", k]; for (int i = 0; i < 4; i++) { m = [NSMutableParagraphStyle new]; [m setValue:@(vals[i]) forKey:k]; [o appendFormat:@" %g->%g", vals[i], [[m valueForKey:k] doubleValue]]; } L(@"%@", o); }
        { NSMutableString *o = [NSMutableString stringWithString:@"hyphenationFactor:"]; float hv[] = {-1, 0, 0.5, 1, 2}; for (int i = 0; i < 5; i++) { m = [NSMutableParagraphStyle new]; m.hyphenationFactor = hv[i]; [o appendFormat:@" %g->%g", hv[i], m.hyphenationFactor]; } L(@"%@", o); }
        { NSMutableString *o = [NSMutableString stringWithString:@"alignment:"]; for (long v = -1; v <= 6; v++) { m = [NSMutableParagraphStyle new]; m.alignment = (NSTextAlignment)v; [o appendFormat:@" %ld->%ld", v, (long)m.alignment]; } L(@"%@", o); }
        { NSMutableString *o = [NSMutableString stringWithString:@"lineBreakMode:"]; for (long v = 0; v <= 8; v++) { m = [NSMutableParagraphStyle new]; m.lineBreakMode = (NSLineBreakMode)v; [o appendFormat:@" %ld->%ld", v, (long)m.lineBreakMode]; } L(@"%@", o); }
        { NSMutableString *o = [NSMutableString stringWithString:@"baseWritingDirection:"]; for (long v = -2; v <= 3; v++) { m = [NSMutableParagraphStyle new]; m.baseWritingDirection = (NSWritingDirection)v; [o appendFormat:@" %ld->%ld", v, (long)m.baseWritingDirection]; } L(@"%@", o); }
        { NSMutableString *o = [NSMutableString stringWithString:@"lineBreakStrategy:"]; for (long v = 0; v <= 3; v++) { m = [NSMutableParagraphStyle new]; @try { [m setValue:@(v) forKey:@"lineBreakStrategy"]; [o appendFormat:@" %ld->%ld", v, [[m valueForKey:@"lineBreakStrategy"] longValue]]; } @catch (NSException *e) { [o appendString:@" n/a"]; } } L(@"%@", o); }
        { NSMutableString *o = [NSMutableString stringWithString:@"tighteningFactorForTruncation:"]; for (double v = -0.5; v <= 1.5; v += 0.5) { m = [NSMutableParagraphStyle new]; @try { [m setValue:@(v) forKey:@"tighteningFactorForTruncation"]; [o appendFormat:@" %g->%g", v, [[m valueForKey:@"tighteningFactorForTruncation"] doubleValue]]; } @catch (NSException *e) { [o appendString:@" n/a"]; } } L(@"%@", o); }
        m = [NSMutableParagraphStyle new]; m.allowsDefaultTighteningForTruncation = YES; L(@"allowsDefaultTighteningForTruncation YES -> %d ; tighteningFactor %@", m.allowsDefaultTighteningForTruncation, [m valueForKey:@"tighteningFactorForTruncation"]);

        L(@"== tab stops");
        m = [NSMutableParagraphStyle new];
        NSTextTab *t10 = [[NSTextTab alloc] initWithType:NSLeftTabStopType location:10], *t50 = [[NSTextTab alloc] initWithType:NSRightTabStopType location:50], *t30 = [[NSTextTab alloc] initWithType:NSCenterTabStopType location:30];
        m.tabStops = @[t50, t10, t30]; L(@"set 50,10,30 -> %@", Tabs(m.tabStops));
        m.tabStops = @[]; L(@"set empty -> count %lu", (unsigned long)m.tabStops.count);
        m.tabStops = nil; L(@"set nil -> count %lu", (unsigned long)m.tabStops.count);
        Try(@"tabStops with a string", ^{ m.tabStops = @[@"x"]; L(@"set string -> %@", Tabs(m.tabStops)); });
        m = [NSMutableParagraphStyle new]; Try(@"addTabStop", ^{ [m addTabStop:t50]; [m addTabStop:t10]; [m addTabStop:t30]; [m addTabStop:[[NSTextTab alloc] initWithType:NSLeftTabStopType location:10]]; L(@"after adds (%lu): %@", (unsigned long)m.tabStops.count, Tabs(m.tabStops)); });
        Try(@"removeTabStop", ^{ [m removeTabStop:t30]; L(@"after remove 30 (%lu)", (unsigned long)m.tabStops.count); [m removeTabStop:[[NSTextTab alloc] initWithType:NSLeftTabStopType location:10]]; L(@"after remove equal 10 (%lu)", (unsigned long)m.tabStops.count); });
        NSMutableParagraphStyle *src = [NSMutableParagraphStyle new]; src.alignment = NSTextAlignmentCenter; src.headIndent = 7; src.tabStops = @[t30]; src.lineBreakMode = NSLineBreakByTruncatingTail;
        m = [NSMutableParagraphStyle new]; [m setParagraphStyle:src]; Dump(@"setParagraphStyle copy", m);
        Try(@"setParagraphStyle nil", ^{ [m setParagraphStyle:nil]; Dump(@"after nil", m); });

        L(@"== copies, equality, hash, description");
        NSMutableParagraphStyle *a = [NSMutableParagraphStyle new], *b = [NSMutableParagraphStyle new];
        L(@"equal fresh %d ; hash equal %d ; default equals fresh %d ; fresh equals default %d", [a isEqual:b], a.hash == b.hash, [d isEqual:a], [a isEqual:d]);
        a.lineSpacing = 2; L(@"after lineSpacing %d ; copy equal %d ; mutableCopy equal %d", [a isEqual:b], [a isEqual:[a copy]], [a isEqual:[a mutableCopy]]);
        b.lineSpacing = 2; b.alignment = NSTextAlignmentRight; L(@"other alignment %d", [a isEqual:b]);
        { NSMutableParagraphStyle *x = [NSMutableParagraphStyle new], *y = [NSMutableParagraphStyle new]; y.tabStops = @[t10]; L(@"tabStops differ -> equal %d", [x isEqual:y]);
          y = [NSMutableParagraphStyle new]; y.hyphenationFactor = 0.5; L(@"hyphenation differs -> equal %d", [x isEqual:y]); y = [NSMutableParagraphStyle new]; y.allowsDefaultTighteningForTruncation = NO; L(@"tightening differs -> equal %d", [x isEqual:y]);
          y = [NSMutableParagraphStyle new]; [y setValue:@0.5 forKey:@"tighteningFactorForTruncation"]; L(@"tightening factor differs -> equal %d", [x isEqual:y]);
          y = [NSMutableParagraphStyle new]; [y setValue:@1 forKey:@"lineBreakStrategy"]; L(@"line break strategy differs -> equal %d", [x isEqual:y]);
          y = [NSMutableParagraphStyle new]; y.lineBreakMode = NSLineBreakByClipping; L(@"line break mode differs -> equal %d", [x isEqual:y]);
          y = [NSMutableParagraphStyle new]; y.lineHeightMultiple = 2; L(@"multiple differs -> equal %d", [x isEqual:y]);
          y = [NSMutableParagraphStyle new]; y.paragraphSpacingBefore = 2; L(@"spacing before differs -> equal %d", [x isEqual:y]);
          y = [NSMutableParagraphStyle new]; [y setValue:@YES forKey:@"usesDefaultHyphenation"]; L(@"usesDefaultHyphenation differs -> equal %d", [x isEqual:y]);
          y = [NSMutableParagraphStyle new]; y.tabStops = [y.tabStops copy]; L(@"tabStops reassigned -> equal %d", [x isEqual:y]);
          L(@"nil equal %d ; other class equal %d", [x isEqual:nil], [x isEqual:@"x"]); }
        { NSMutableParagraphStyle *x = [NSMutableParagraphStyle new], *y = [NSMutableParagraphStyle new];
          y = [NSMutableParagraphStyle new]; y.baseWritingDirection = NSWritingDirectionRightToLeft; L(@"direction differs -> equal %d", [x isEqual:y]); y = [NSMutableParagraphStyle new]; y.defaultTabInterval = 4; L(@"tab interval differs -> equal %d", [x isEqual:y]); }
        L(@"copy of a mutable is independent: %d", ^{ NSMutableParagraphStyle *x = [NSMutableParagraphStyle new]; NSParagraphStyle *c = [x copy]; x.headIndent = 9; return c.headIndent == 0; }());
        L(@"description of default: %@", [d description]);
        src.firstLineHeadIndent = 3; src.baseWritingDirection = NSWritingDirectionRightToLeft; src.hyphenationFactor = 0.25; src.lineHeightMultiple = 1.5; src.minimumLineHeight = 10; src.maximumLineHeight = 20; src.paragraphSpacing = 4; src.paragraphSpacingBefore = 2; src.tailIndent = -5; src.defaultTabInterval = 36;
        L(@"description of configured: %@", [src description]);

        L(@"== NSTextTab");
        NSTextTab *t = [[NSTextTab alloc] initWithType:NSDecimalTabStopType location:42.5];
        L(@"initWithType decimal: %@ ; description %@", Tab(t), Mask([t description]));
        for (long al = 0; al < 6; al++) L(@"description of alignment %ld: %@", al, [[[NSTextTab alloc] initWithTextAlignment:(NSTextAlignment)al location:12.25 options:@{}] description]);
        L(@"description with options: %@", Mask([[[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft location:3 options:@{@"k": @"v"}] description]));
        for (long ty = 0; ty < 5; ty++) { NSTextTab *u = [[NSTextTab alloc] initWithType:(NSTextTabType)ty location:1]; L(@"type %ld -> alignment %ld options %lu", ty, (long)u.alignment, (unsigned long)u.options.count); }
        for (long al = 0; al < 5; al++) { NSTextTab *u = [[NSTextTab alloc] initWithTextAlignment:(NSTextAlignment)al location:2 options:@{}]; L(@"alignment %ld -> %ld", al, (long)u.alignment); }
        NSTextTab *w = [[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft location:-4 options:@{NSTabColumnTerminatorsAttributeName: [NSCharacterSet characterSetWithCharactersInString:@",."]}];
        L(@"negative location %g ; options keys %@", w.location, [w.options allKeys]);
        L(@"copy %@ same object %d ; equal same %d ; equal other location %d ; equal other alignment %d ; hash equal %d", NSStringFromClass([[t copy] class]), [t copy] == t, [t isEqual:[[NSTextTab alloc] initWithType:NSDecimalTabStopType location:42.5]], [t isEqual:[[NSTextTab alloc] initWithType:NSDecimalTabStopType location:43]], [t isEqual:[[NSTextTab alloc] initWithType:NSLeftTabStopType location:42.5]], t.hash == [[NSTextTab alloc] initWithType:NSDecimalTabStopType location:42.5].hash);
        L(@"terminators for en: %@ ; protocols secureCoding=%d coding=%d", [NSTextTab columnTerminatorsForLocale:[NSLocale localeWithLocaleIdentifier:@"en_US"]] ? @"set" : @"nil", (int)[NSTextTab supportsSecureCoding], [t conformsToProtocol:@protocol(NSCoding)]);
        L(@"default tab options: %@", Tabs(@[[[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft location:0 options:@{}]]));

        L(@"== coding");
        void (^arch)(NSString *, id) = ^(NSString *name, id obj) { Try(name, ^{ NSData *dd = [NSKeyedArchiver archivedDataWithRootObject:obj requiringSecureCoding:YES error:NULL]; NSDictionary *pl = [NSPropertyListSerialization propertyListWithData:dd options:0 format:NULL error:NULL];
            NSMutableArray *lines = [NSMutableArray array]; for (id o in pl[@"$objects"]) { if ([o isKindOfClass:[NSDictionary class]]) { if (o[@"$classname"]) [lines addObject:[NSString stringWithFormat:@"class %@", o[@"$classes"]]]; else { NSMutableArray *ks = [NSMutableArray array]; for (NSString *k in [[o allKeys] sortedArrayUsingSelector:@selector(compare:)]) { id v = o[k]; [ks addObject:[v isKindOfClass:[NSNumber class]] ? [NSString stringWithFormat:@"%@=%@", k, v] : k]; } [lines addObject:[NSString stringWithFormat:@"keys %@", [ks componentsJoinedByString:@","]]]; } } }
            L(@"%@: %@", name, [lines componentsJoinedByString:@" | "]);
            NSError *err = nil; id back = [NSKeyedUnarchiver unarchivedObjectOfClass:[obj class] fromData:dd error:&err]; L(@"  round trip %@ equal=%d%@", NSStringFromClass([back class]), [back isEqual:obj], err ? [NSString stringWithFormat:@" error %ld", (long)err.code] : @""); }); };
        { NSMutableParagraphStyle *e1 = [NSMutableParagraphStyle new]; e1.alignment = NSTextAlignmentLeft; e1.tabStops = @[]; e1.allowsDefaultTighteningForTruncation = NO; arch(@"left, no tabs, no tightening", e1);
          NSMutableParagraphStyle *e2 = [NSMutableParagraphStyle new]; e2.alignment = NSTextAlignmentRight; e2.baseWritingDirection = NSWritingDirectionLeftToRight; e2.lineBreakMode = NSLineBreakByCharWrapping; arch(@"right, ltr, char wrapping", e2);
          NSMutableParagraphStyle *e3 = [NSMutableParagraphStyle new]; e3.alignment = NSTextAlignmentJustified; [e3 setValue:@1 forKey:@"lineBreakStrategy"]; [e3 setValue:@0.5 forKey:@"tighteningFactorForTruncation"]; [e3 setValue:@YES forKey:@"usesDefaultHyphenation"]; arch(@"justified, strategy, tightening factor, default hyphenation", e3); }
        arch(@"default style", d); arch(@"configured style", [src copy]); arch(@"mutable style", src); arch(@"tab", t); arch(@"left tab", [[NSTextTab alloc] initWithType:NSLeftTabStopType location:7]); arch(@"tab with options", [[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentRight location:7 options:@{@"k": @"v"}]);
    }
    return 0;
}
