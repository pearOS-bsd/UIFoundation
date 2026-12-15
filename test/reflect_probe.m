/* A probe that works through the Objective-C runtime only, so the same file runs against Apple's classes (-DAPPLE_APPKIT, linked with AppKit) and ours (compiled in, Foundation only).
 * For every class named in CLASSES it prints the superclass chain, the protocols, the public methods and properties (names and types), the defaults of every readable property of a new object, what the
 * setters keep for a few values, copy classes, equality, description, the keys of the keyed archive and the exceptions.  No pointers. */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#ifdef APPLE_APPKIT
#import <AppKit/AppKit.h>
#endif

static void L(NSString *fmt, ...) { va_list ap; va_start(ap, fmt); NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap]; va_end(ap); printf("%s\n", s.UTF8String); }
static NSString *Mask(NSString *s) { s = [s stringByReplacingOccurrencesOfString:@"0x[0-9a-fA-F]+" withString:@"0xPTR" options:NSRegularExpressionSearch range:NSMakeRange(0, s.length)]; return [s stringByReplacingOccurrencesOfString:@"\n" withString:@" "]; }
static NSString *V(id v) { if (!v) return @"nil"; if ([v isKindOfClass:[NSArray class]]) return [NSString stringWithFormat:@"array(%lu)", (unsigned long)[v count]]; if ([v isKindOfClass:[NSString class]] || [v isKindOfClass:[NSNumber class]]) return [v description]; return [NSString stringWithFormat:@"<%@>", NSStringFromClass([v class])]; }

static void Probe(NSString *name)
{
    Class c = NSClassFromString(name);
    L(@"=== %@", name);
    if (!c) { L(@"absent"); return; }
    NSMutableArray *chain = [NSMutableArray array]; for (Class k = c; k; k = class_getSuperclass(k)) [chain addObject:NSStringFromClass(k)];
    L(@"chain: %@", [chain componentsJoinedByString:@" > "]);
    unsigned n = 0; Protocol * __unsafe_unretained *ps = class_copyProtocolList(c, &n); NSMutableArray *pn = [NSMutableArray array]; for (unsigned i = 0; i < n; i++) { NSString *s = NSStringFromProtocol(ps[i]); if (![s hasPrefix:@"_"]) [pn addObject:s]; } free(ps);
    L(@"protocols: %@", [[pn sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@" "]);
    for (int meta = 0; meta < 2; meta++) { Class k = meta ? object_getClass(c) : c; Method *ms = class_copyMethodList(k, &n); NSMutableArray *names = [NSMutableArray array];
        for (unsigned i = 0; i < n; i++) { NSString *s = NSStringFromSelector(method_getName(ms[i])); if ([s hasPrefix:@"_"] || [s hasPrefix:@"."] || [s isEqualToString:@"dealloc"]) continue; [names addObject:s]; } free(ms);
        L(@"%@methods (%lu): %@", meta ? @"class " : @"", (unsigned long)names.count, [[names sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@" "]); }
    objc_property_t *pp = class_copyPropertyList(c, &n); NSMutableArray *props = [NSMutableArray array];
    for (unsigned i = 0; i < n; i++) { NSString *pnm = @(property_getName(pp[i])); if ([pnm hasPrefix:@"_"]) continue; [props addObject:pnm]; } free(pp);
    props = [[props sortedArrayUsingSelector:@selector(compare:)] mutableCopy];
    L(@"properties: %@", [props componentsJoinedByString:@" "]);
    id o = nil; @try { o = [[c alloc] init]; } @catch (NSException *e) { L(@"init raised %@", e.name); }
    if (!o) return;
    NSMutableString *d = [NSMutableString stringWithString:@"defaults:"];
    for (NSString *p in props) { @try { [d appendFormat:@" %@=%@", p, V([o valueForKey:p])]; } @catch (NSException *e) { [d appendFormat:@" %@=n/a", p]; } }
    L(@"%@", d);
    for (NSString *p in props) {
        objc_property_t pr = class_getProperty(c, p.UTF8String); char *ro = property_copyAttributeValue(pr, "R"); BOOL readonly = ro != NULL; free(ro); if (readonly) continue;
        char *t = property_copyAttributeValue(pr, "T"); NSString *type = @(t ?: ""); free(t); NSArray *samples;
        if ([type hasPrefix:@"d"] || [type hasPrefix:@"f"]) samples = @[@(-3.0), @0.0, @2.5, @1e9]; else if ([type hasPrefix:@"q"] || [type hasPrefix:@"Q"] || [type hasPrefix:@"i"] || [type hasPrefix:@"I"] || [type hasPrefix:@"l"] || [type hasPrefix:@"s"]) samples = @[@(-1), @0, @1, @2, @3, @7, @200];
        else if ([type hasPrefix:@"c"] || [type hasPrefix:@"B"]) samples = @[@YES, @NO]; else if ([type hasPrefix:@"@\"NSString\""]) samples = @[@"abc", @""]; else if ([type hasPrefix:@"@\"NSArray\""]) samples = @[@[], @[@"x"]]; else continue;
        NSMutableString *r = [NSMutableString stringWithFormat:@"set %@ (%@):", p, type]; id fresh = [[c alloc] init];
        for (id sv in samples) { @try { [fresh setValue:sv forKey:p]; [r appendFormat:@" %@->%@", sv, V([fresh valueForKey:p])]; } @catch (NSException *e) { [r appendFormat:@" %@->%@", sv, e.name]; } }
        L(@"%@", r);
    }
    @try { id cp = [o copy]; L(@"copy: %@ same=%d equal=%d", NSStringFromClass([cp class]), cp == o, [cp isEqual:o]); } @catch (NSException *e) { L(@"copy raised %@", e.name); }
    @try { id cp = [o mutableCopy]; L(@"mutableCopy: %@", NSStringFromClass([cp class])); } @catch (NSException *e) { L(@"mutableCopy raised %@", e.name); }
    L(@"equal fresh: %d hash equal: %d isEqual nil: %d", [o isEqual:[[c alloc] init]], [o hash] == [[[c alloc] init] hash], [o isEqual:nil]);
    L(@"description: %@", Mask([o description]));
    if ([o conformsToProtocol:@protocol(NSCoding)]) @try {
        NSData *dd = [NSKeyedArchiver archivedDataWithRootObject:o requiringSecureCoding:NO error:NULL]; NSDictionary *pl = [NSPropertyListSerialization propertyListWithData:dd options:0 format:NULL error:NULL]; NSMutableArray *lines = [NSMutableArray array];
        for (id x in pl[@"$objects"]) { if ([x isKindOfClass:[NSDictionary class]]) { if (x[@"$classname"]) [lines addObject:[NSString stringWithFormat:@"class %@", [x[@"$classes"] componentsJoinedByString:@">"]]]; else { NSMutableArray *ks = [NSMutableArray array]; for (NSString *k in [[x allKeys] sortedArrayUsingSelector:@selector(compare:)]) { id v = x[k]; [ks addObject:[v isKindOfClass:[NSNumber class]] ? [NSString stringWithFormat:@"%@=%@", k, v] : k]; } [lines addObject:[NSString stringWithFormat:@"keys %@", [ks componentsJoinedByString:@","]]]; } } }
        L(@"archive: %@", [lines componentsJoinedByString:@" | "]);
        NSError *err = nil; id back = [NSKeyedUnarchiver unarchivedObjectOfClass:c fromData:dd error:&err]; L(@"round trip: %@ equal=%d", NSStringFromClass([back class]), [back isEqual:o]);
    } @catch (NSException *e) { L(@"archive raised %@", e.name); }
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        for (NSString *n in @[CLASSES]) Probe(n);
    }
    return 0;
}
