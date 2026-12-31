/* NSFont and NSFontDescriptor as a program sees them.  Built against the AppKit headers and linked with AppKit (Apple's) or with our
 * libUIFoundation.dylib only; the two outputs must be the same.  No pointers. */
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#import <objc/runtime.h>

static void P(NSString *f, ...) { va_list a; va_start(a, f); puts([[NSString alloc] initWithFormat:f arguments:a].UTF8String); va_end(a); }
static NSString *V(id v) {
    if ([v isKindOfClass:[NSDictionary class]]) { NSMutableString *s = [NSMutableString stringWithString:@"{"];
        for (id k in [[v allKeys] sortedArrayUsingSelector:@selector(compare:)]) [s appendFormat:@"%@=%@; ", k, V(v[k])]; return [s stringByAppendingString:@"}"]; }
    return [v description];
}
static void F(NSString *what, NSFont *f) {
    if (!f) { P(@"%@: nil", what); return; }
    P(@"%@: %@ / %@ / %@ size=%g", what, f.fontName, f.familyName, f.displayName, f.pointSize);
    P(@"  asc=%.9g desc=%.9g lead=%.9g cap=%.9g x=%.9g ul=%.9g,%.9g italic=%.9g glyphs=%lu fixed=%d/%d", f.ascender, f.descender, f.leading, f.capHeight, f.xHeight,
      f.underlinePosition, f.underlineThickness, f.italicAngle, (unsigned long)f.numberOfGlyphs, f.isFixedPitch, f.fixedPitch);
    NSRect b = f.boundingRectForFont; NSSize m = f.maximumAdvancement; const CGFloat *x = f.matrix;
    P(@"  bbox=%.9g,%.9g,%.9g,%.9g maxadv=%.9g,%.9g matrix=%g,%g,%g,%g,%g,%g", b.origin.x, b.origin.y, b.size.width, b.size.height, m.width, m.height, x[0], x[1], x[2], x[3], x[4], x[5]);
    NSAffineTransformStruct t = f.textTransform.transformStruct;
    P(@"  textTransform=%g,%g,%g,%g,%g,%g enc=%lu vertical=%d rendering=%lu screen=%@ printer=%@", t.m11, t.m12, t.m21, t.m22, t.tX, t.tY, (unsigned long)f.mostCompatibleStringEncoding, f.isVertical, (unsigned long)f.renderingMode, f.screenFont.fontName, f.printerFont.fontName);
    CGGlyph g = [f respondsToSelector:@selector(glyphWithName:)] ? (CGGlyph)[f glyphWithName:@"A"] : 0;
    NSSize ad = [f advancementForCGGlyph:g]; NSRect gb = [f boundingRectForCGGlyph:g];
    P(@"  A glyph=%u adv=%.9g,%.9g box=%.9g,%.9g,%.9g,%.9g covered=%d", g, ad.width, ad.height, gb.origin.x, gb.origin.y, gb.size.width, gb.size.height, [f.coveredCharacterSet characterIsMember:'A']);
}
static void D(NSString *what, NSFontDescriptor *d) {
    if (!d) { P(@"%@: nil", what); return; }
    P(@"%@: ps=%@ size=%g traits=0x%x attributes=%@", what, d.postscriptName, d.pointSize, (unsigned)d.symbolicTraits, V(d.fontAttributes));
    P(@"  family=%@ name=%@ size=%@ face=%@ matrix=%d", [d objectForKey:NSFontFamilyAttribute], [d objectForKey:NSFontNameAttribute], [d objectForKey:NSFontSizeAttribute], [d objectForKey:NSFontFaceAttribute], d.matrix != nil);
}
int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        for (NSString *n in @[@"Helvetica", @"Helvetica-Bold", @"Times-Roman", @"Courier", @"Menlo-Regular", @"HelveticaNeue-Italic", @"Times New Roman", @"helvetica", @"NoSuchFont", @"LucidaGrande", @".AppleSystemUIFont"])
            F([NSString stringWithFormat:@"name %@", n], [NSFont fontWithName:n size:13]);
        F(@"size 0", [NSFont fontWithName:@"Helvetica" size:0]); F(@"size -3", [NSFont fontWithName:@"Helvetica" size:-3]);
        F(@"system 13", [NSFont systemFontOfSize:13]); F(@"system 0", [NSFont systemFontOfSize:0]); F(@"system 24", [NSFont systemFontOfSize:24]);
        F(@"bold 13", [NSFont boldSystemFontOfSize:13]);
        for (NSNumber *w in @[@-1, @0.1, @0.5, @1, @-0.8, @-0.6, @-0.4, @0, @0.23, @0.3, @0.4, @0.56, @0.62]) F([NSString stringWithFormat:@"weight %@", w], [NSFont systemFontOfSize:12 weight:w.doubleValue]);
        F(@"mono", [NSFont monospacedSystemFontOfSize:12 weight:0]); F(@"mono bold", [NSFont monospacedSystemFontOfSize:12 weight:0.4]); F(@"monodigit", [NSFont monospacedDigitSystemFontOfSize:12 weight:0]);
        F(@"user", [NSFont userFontOfSize:0]); F(@"userFixed", [NSFont userFixedPitchFontOfSize:0]);
        F(@"label", [NSFont labelFontOfSize:0]); F(@"menu", [NSFont menuFontOfSize:0]); F(@"menubar", [NSFont menuBarFontOfSize:0]); F(@"message", [NSFont messageFontOfSize:0]);
        F(@"title", [NSFont titleBarFontOfSize:0]); F(@"tooltip", [NSFont toolTipsFontOfSize:0]); F(@"control", [NSFont controlContentFontOfSize:0]); F(@"palette", [NSFont paletteFontOfSize:0]);
        P(@"sizes system=%g small=%g label=%g", NSFont.systemFontSize, NSFont.smallSystemFontSize, NSFont.labelFontSize);
        for (int c = 0; c < 5; c++) P(@"control size %d = %g", c, [NSFont systemFontSizeForControlSize:c]);
        NSFont *h = [NSFont fontWithName:@"Helvetica" size:12], *h2 = [NSFont fontWithName:@"Helvetica" size:12], *h3 = [h fontWithSize:20];
        F(@"fontWithSize 20", h3);
        P(@"same=%d equal=%d hashEq=%d copySame=%d sizeDiffers=%d", h == h2, [h isEqual:h2], h.hash == h2.hash, [h copy] == h, [h isEqual:h3]);
        P(@"cf=%d bridged=%d isKind=%d", CFGetTypeID((__bridge CFTypeRef)h) == CTFontGetTypeID(), CTFontGetSize((__bridge CTFontRef)h) == 12, [h isKindOfClass:[NSFont class]]);
        CTFontRef ct = CTFontCreateWithName(CFSTR("Courier"), 11, NULL);
        NSFont *fromCT = (__bridge NSFont *)ct;
        P(@"CT object is NSFont=%d name=%@ size=%g", [fromCT isKindOfClass:[NSFont class]], fromCT.fontName, fromCT.pointSize);
        CFRelease(ct);
        NSFontDescriptor *d = h.fontDescriptor;
        D(@"descriptor", d); D(@"system descriptor", [NSFont systemFontOfSize:13].fontDescriptor);
        D(@"bold", [d fontDescriptorWithSymbolicTraits:NSFontDescriptorTraitBold]); D(@"italic", [d fontDescriptorWithSymbolicTraits:NSFontDescriptorTraitItalic]);
        D(@"sized", [d fontDescriptorWithSize:30]); D(@"family", [d fontDescriptorWithFamily:@"Courier"]); D(@"face", [d fontDescriptorWithFace:@"Bold"]);
        D(@"adding", [d fontDescriptorByAddingAttributes:@{NSFontSizeAttribute: @7}]);
        D(@"byName", [NSFontDescriptor fontDescriptorWithName:@"Menlo-Regular" size:9]); D(@"byAttrs", [NSFontDescriptor fontDescriptorWithFontAttributes:@{NSFontFamilyAttribute: @"Courier"}]);
        D(@"empty", [NSFontDescriptor fontDescriptorWithFontAttributes:nil]);
        F(@"from descriptor", [NSFont fontWithDescriptor:d size:0]); F(@"from descriptor 18", [NSFont fontWithDescriptor:d size:18]);
        F(@"from bold", [NSFont fontWithDescriptor:[d fontDescriptorWithSymbolicTraits:NSFontDescriptorTraitBold] size:14]);
        F(@"from family", [NSFont fontWithDescriptor:[NSFontDescriptor fontDescriptorWithFontAttributes:@{NSFontFamilyAttribute: @"Courier"}] size:14]);
        F(@"from unknown", [NSFont fontWithDescriptor:[NSFontDescriptor fontDescriptorWithFontAttributes:@{NSFontNameAttribute: @"NoSuchFont"}] size:14]);
        F(@"from empty", [NSFont fontWithDescriptor:[NSFontDescriptor fontDescriptorWithFontAttributes:@{}] size:14]);
        CGFloat mat[6] = {20, 0, 5, 10, 0, 0}; F(@"matrix", [NSFont fontWithName:@"Helvetica" matrix:mat]);
        P(@"matching=%lu", (unsigned long)[[d matchingFontDescriptorsWithMandatoryKeys:[NSSet setWithObject:NSFontFamilyAttribute]] count]);
        P(@"descriptor equal=%d cf=%d", [d isEqual:h2.fontDescriptor], CFGetTypeID((__bridge CFTypeRef)d) == CTFontDescriptorGetTypeID());
        for (NSFont *f in @[h, [NSFont systemFontOfSize:13], [NSFont boldSystemFontOfSize:11], [NSFont systemFontOfSize:12 weight:0.23], [NSFont systemFontOfSize:12 weight:-0.8], [NSFont systemFontOfSize:12 weight:-0.6],
            [NSFont systemFontOfSize:12 weight:-0.4], [NSFont systemFontOfSize:12 weight:0.3], [NSFont systemFontOfSize:12 weight:0.56], [NSFont systemFontOfSize:12 weight:0.62], [NSFont monospacedSystemFontOfSize:12 weight:0]]) {
            NSData *a = [NSKeyedArchiver archivedDataWithRootObject:f requiringSecureCoding:YES error:NULL];
            NSDictionary *pl = [NSPropertyListSerialization propertyListWithData:a options:0 format:NULL error:NULL];
            for (id o in pl[@"$objects"]) if ([o isKindOfClass:[NSDictionary class]] && o[@"NSSize"]) { NSMutableArray *ks = [NSMutableArray array];
                for (NSString *k in [[o allKeys] sortedArrayUsingSelector:@selector(compare:)]) [ks addObject:[k isEqual:@"NSSize"] || [k isEqual:@"NSfFlags"] ? [NSString stringWithFormat:@"%@=%@", k, o[k]] : k]; P(@"archive keys %@", [ks componentsJoinedByString:@" "]); }
            for (id o in pl[@"$objects"]) if ([o isKindOfClass:[NSString class]]) P(@"  archive string %@", o);
            for (id o in pl[@"$objects"]) if ([o isKindOfClass:[NSDictionary class]] && o[@"$classname"]) P(@"  archive class %@", o[@"$classname"]);
            NSError *e = nil; NSFont *u = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSFont class] fromData:a error:&e];
            P(@"unarchived %@ %g equal=%d err=%@", u.fontName, u.pointSize, [u isEqual:f], e.domain);
        }
    }
    return 0;
}
