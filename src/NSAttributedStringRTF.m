/* NSAttributedStringRTF.m -- RTF as AppKit writes it (cocoartf), and a reader for it and for plain RTF.  BSD-2-Clause, compiled with ARC.
 * The control words and their order are those of Apple's output for test/rich_probe.m.  Not handled: attachments (RTFD), tables, lists,
 * style sheets and pictures (skipped when read). */
#import "NSAttributedStringRTF.h"
#import <CoreText/CoreText.h>
#import "NSParagraphStyle.h"
#import "NSTextTab.h"
#import "NSShadow.h"

@interface NSObject (UIFRTF)
+ (id)colorWithSRGBRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a;
+ (id)colorWithCalibratedRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a;
+ (id)fontWithName:(NSString *)name size:(CGFloat)size;
- (CGColorRef)CGColor;
@end

static NSString *const Tabs = @"\\tx560\\tx1120\\tx1680\\tx2240\\tx2800\\tx3360\\tx3920\\tx4480\\tx5040\\tx5600\\tx6160\\tx6720";

/* MARK: writing */

typedef struct { int font, size, bold, italic, fg, bg, underline, strike, superscript, baseline; CGFloat kern; } State;

@interface UIFRTFWriter : NSObject {
@public
    NSMutableString *fonts, *colors, *expanded, *body;
    NSMutableArray *fontNames, *colorKeys;
    State state;
    BOOL wroteUnicodeSkip, pendingColor;
    NSString *paragraph;
}
@end
@implementation UIFRTFWriter
@end

/* the index of a colour in the colour table; 0 is "no colour", 1 is white */
static int ColorIndex(UIFRTFWriter *w, id color) {
    if (![color respondsToSelector:@selector(CGColor)]) return 0;
    CGColorRef cg = [color CGColor];
    NSString *space = CFBridgingRelease(CGColorSpaceCopyName(CGColorGetColorSpace(cg)));
    BOOL srgb = [space isEqualToString:(__bridge NSString *)kCGColorSpaceSRGB];
    const CGFloat *v = CGColorGetComponents(cg);
    CGColorSpaceRef rgb = CGColorSpaceCreateWithName(kCGColorSpaceGenericRGB);
    CGColorRef generic = CGColorCreateCopyByMatchingToColorSpace(rgb, kCGRenderingIntentDefault, cg, NULL);
    CGColorSpaceRelease(rgb);
    if (!generic) return 0;
    const CGFloat *g = CGColorGetComponents(generic);
    NSString *entry = [NSString stringWithFormat:@"\\red%ld\\green%ld\\blue%ld;", lround(g[0] * 255), lround(g[1] * 255), lround(g[2] * 255)];
    BOOL own = srgb && CGColorGetNumberOfComponents(cg) == 4;
    const CGFloat *s = own ? v : g;
    NSString *exact = [NSString stringWithFormat:@"\\%@\\c%ld\\c%ld\\c%ld", own ? @"cssrgb" : @"csgenericrgb", lround(s[0] * 100000), lround(s[1] * 100000), lround(s[2] * 100000)];
    CGColorRelease(generic);
    NSString *key = [entry stringByAppendingString:exact];
    NSUInteger i = [w->colorKeys indexOfObject:key];
    if (i == NSNotFound) {
        i = w->colorKeys.count;
        [w->colorKeys addObject:key];
        [w->colors appendString:entry];
        [w->expanded appendFormat:@"%@;", exact];
    }
    return (int)i + 2;
}

/* The RTF class of a font family, as -[NSRTFWriter writeFontTable] finds it (decompiled, macOS 26.7.2): by name only, from five names of its own
 * and the lists of NSRTFFontFamilyMappings.plist in UIFoundation's resources (a file of the system, read where it is installed); else fnil. */
static NSString *RTFFontClass(NSString *family) {
    static NSDictionary *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *d = [@{@"Times-Roman": @"froman", @"Helvetica": @"fswiss", @"Courier": @"fmodern", @"Ohlfs": @"fmodern", @"Symbol": @"ftech"} mutableCopy];
        NSDictionary *file = [NSDictionary dictionaryWithContentsOfFile:@"/System/Library/PrivateFrameworks/UIFoundation.framework/Resources/NSRTFFontFamilyMappings.plist"];
        for (NSString *kind in @[@"roman", @"swiss", @"modern", @"script", @"decor", @"tech", @"bidi"])
            for (NSString *name in file[kind]) d[name] = [@"f" stringByAppendingString:kind];
        table = d;
    });
    return (family ? table[family] : nil) ?: @"fnil";
}

/* +[NSRTFWriter cocoaVersion] (decompiled, macOS 26.7.2): the default _NSRTFWriterCocoaVersion when it is at least 1, else UIFoundation's version
 * number (CFBundleVersion of the framework of the system; 0 where it is not installed) plus 1851 */
static long CocoaVersion(void) {
    static long version;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        double v = [[[NSUserDefaults standardUserDefaults] objectForKey:@"_NSRTFWriterCocoaVersion"] doubleValue];
        if (v < 1) v = [[NSDictionary dictionaryWithContentsOfFile:@"/System/Library/PrivateFrameworks/UIFoundation.framework/Resources/Info.plist"][@"CFBundleVersion"] doubleValue] + 1851;
        version = (long)v;
    });
    return version;
}

static int FontIndex(UIFRTFWriter *w, CTFontRef font) {
    NSString *name = CFBridgingRelease(CTFontCopyPostScriptName(font));
    NSUInteger i = [w->fontNames indexOfObject:name];
    if (i != NSNotFound) return (int)i;
    i = w->fontNames.count;
    [w->fontNames addObject:name];
    NSString *family = RTFFontClass(CFBridgingRelease(CTFontCopyFamilyName(font)));
    [w->fonts appendFormat:@"\\f%lu\\%@\\fcharset0 %@;", i, family, name];
    if (i % 3 == 2) [w->fonts appendString:@"\n"];
    return (int)i;
}

static void AppendText(UIFRTFWriter *w, NSString *text) {
    static const unichar high[32] = { 0x20AC, 0, 0x201A, 0x192, 0x201E, 0x2026, 0x2020, 0x2021, 0x2C6, 0x2030, 0x160, 0x2039, 0x152, 0, 0x17D, 0,
        0, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x2DC, 0x2122, 0x161, 0x203A, 0x153, 0, 0x17E, 0x178 };
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if (c == '\\' || c == '{' || c == '}') [w->body appendFormat:@"\\%C", c];
        else if (c == '\n' || c == '\r') [w->body appendString:@"\\\n"];
        else if (c == '\t' || (c >= 0x20 && c < 0x7F)) [w->body appendFormat:@"%C", c];
        else {
            int code = c >= 0xA0 && c <= 0xFF ? c : 0;
            for (int k = 0; k < 32 && !code; k++) if (high[k] == c) code = 0x80 + k;
            if (code) [w->body appendFormat:@"\\'%02x", code];
            else {
                if (!w->wroteUnicodeSkip) [w->body appendString:@"\\uc0"];
                w->wroteUnicodeSkip = YES;
                [w->body appendFormat:@"\\u%u ", c];
            }
        }
    }
}

static long Twips(CGFloat points) { return lround(points * 20); }

static NSString *ParagraphWords(NSParagraphStyle *p) {
    NSMutableString *s = [NSMutableString stringWithString:@"\\pard"];
    if (!p) p = NSParagraphStyle.defaultParagraphStyle;
    for (NSTextTab *t in p.tabStops)
        [s appendFormat:@"%@\\tx%ld", t.alignment == NSTextAlignmentCenter ? @"\\tqc" : t.alignment == NSTextAlignmentRight ? @"\\tqr" : @"", Twips(t.location)];
    if (p.headIndent != 0) [s appendFormat:@"\\li%ld", Twips(p.headIndent)];
    if (p.firstLineHeadIndent != p.headIndent) [s appendFormat:@"\\fi%ld", Twips(p.firstLineHeadIndent - p.headIndent)];
    if (p.tailIndent < 0) [s appendFormat:@"\\ri%ld", Twips(-p.tailIndent)];
    if (p.defaultTabInterval != 0) [s appendFormat:@"\\pardeftab%ld", Twips(p.defaultTabInterval)];
    if (p.lineHeightMultiple > 0) [s appendFormat:@"\\sl%ld\\slmult1", lround(p.lineHeightMultiple * 240)];
    if (p.minimumLineHeight > 0) [s appendFormat:@"\\sl%ld", Twips(p.minimumLineHeight)];
    if (p.maximumLineHeight > 0) [s appendFormat:@"\\slmaximum%ld", Twips(p.maximumLineHeight)];
    if (p.lineSpacing != 0) [s appendFormat:@"\\slleading%ld", Twips(p.lineSpacing)];
    if (p.paragraphSpacingBefore != 0) [s appendFormat:@"\\sb%ld", Twips(p.paragraphSpacingBefore)];
    if (p.paragraphSpacing != 0) [s appendFormat:@"\\sa%ld", Twips(p.paragraphSpacing)];
    [s appendString:@"\\pardirnatural"];
    NSTextAlignment a = p.alignment;
    [s appendString:a == NSTextAlignmentCenter ? @"\\qc" : a == NSTextAlignmentRight ? @"\\qr" : a == NSTextAlignmentJustified ? @"\\qj" : @""];
    [s appendString:@"\\partightenfactor0\n"];
    return s;
}

/* black is the colour a shadow has when the table has none */
static BOOL Black(CGColorRef color) {
    const CGFloat *v = CGColorGetComponents(color);
    for (size_t i = 0; i + 1 < CGColorGetNumberOfComponents(color); i++) if (v[i] != 0) return NO;
    return YES;
}

static void WriteRun(UIFRTFWriter *w, NSDictionary *a, NSString *text) {
    CTFontRef font = (__bridge CTFontRef)a[@"NSFont"], fallback = NULL;
    if (!font) font = fallback = CTFontCreateWithName(CFSTR("Helvetica"), 12, NULL);
    CTFontSymbolicTraits traits = CTFontGetSymbolicTraits(font);
    State n = w->state, o = w->state;
    n.font = FontIndex(w, font);
    n.size = (int)lround(CTFontGetSize(font) * 2);
    n.bold = (traits & kCTFontTraitBold) != 0;
    n.italic = (traits & kCTFontTraitItalic) != 0;
    n.fg = ColorIndex(w, a[@"NSColor"]);
    n.bg = a[@"NSBackgroundColor"] ? ColorIndex(w, a[@"NSBackgroundColor"]) : 0;
    n.underline = [a[@"NSUnderline"] intValue];
    n.strike = [a[@"NSStrikethrough"] intValue];
    n.superscript = [a[@"NSSuperScript"] intValue];
    n.baseline = (int)lround([a[@"NSBaselineOffset"] doubleValue] * 2);
    n.kern = [a[@"NSKern"] doubleValue];

    BOOL words = NO;
    if (n.font != o.font || n.size != o.size || n.bold != o.bold || n.italic != o.italic) {
        [w->body appendString:@"\n"];
        if (n.font != o.font) [w->body appendFormat:@"\\f%d", n.font];
        if (n.italic != o.italic) [w->body appendString:n.italic ? @"\\i" : @"\\i0"];
        if (n.bold != o.bold) [w->body appendString:n.bold ? @"\\b" : @"\\b0"];
        if (n.size != o.size) [w->body appendFormat:@"\\fs%d", n.size];
        words = YES;
    }
    if (words) [w->body appendString:@" "];
    if (n.fg != o.fg || w->pendingColor) { [w->body appendFormat:@"\\cf%d ", n.fg]; w->pendingColor = NO; }
    if (n.bg != o.bg) [w->body appendFormat:@"\\cb%d ", n.bg ? n.bg : 1];
    if (n.superscript != o.superscript) [w->body appendString:n.superscript > 0 ? @"\\super " : n.superscript < 0 ? @"\\sub " : @"\\nosupersub "];
    if (n.kern != o.kern) [w->body appendFormat:@"\\kerning1\\expnd%ld\\expndtw%ld%@", lround(n.kern * 4), Twips(n.kern), n.kern != 0 ? @"\n" : @" "];
    if (n.baseline != o.baseline) [w->body appendString:n.baseline >= 0 ? [NSString stringWithFormat:@"\\up%d ", n.baseline] : [NSString stringWithFormat:@"\\dn%d ", -n.baseline]];
    if (n.underline != o.underline) [w->body appendString:!n.underline ? @"\\ulnone " : n.underline == 9 ? @"\\uldb " : n.underline == 2 ? @"\\ulth " : @"\\ul "];
    if (n.strike != o.strike) [w->body appendString:n.strike ? @"\\strike \\strikec0 " : @"\\strike0\\striked0 "];
    w->state = n;

    NSShadow *shadow = a[@"NSShadow"];
    if (shadow) {
        CGColorRef cg = [shadow.shadowColor respondsToSelector:@selector(CGColor)] ? [shadow.shadowColor CGColor] : NULL;
        [w->body appendFormat:@"\\shad\\shadx%ld\\shady%ld\\shadr%ld\\shado%ld \\shadc%d ", Twips(shadow.shadowOffset.width), Twips(shadow.shadowOffset.height),
            Twips(shadow.shadowBlurRadius), lround((cg ? CGColorGetAlpha(cg) : 0) * 255), cg && !Black(cg) ? ColorIndex(w, shadow.shadowColor) : 0];
    }
    AppendText(w, text);
    if (shadow) [w->body appendString:@"\\shad0 "];
    if (fallback) CFRelease(fallback);
}

static NSData *Write(NSAttributedString *string) {
    UIFRTFWriter *w = [UIFRTFWriter new];
    w->fonts = [NSMutableString string]; w->colors = [NSMutableString string]; w->expanded = [NSMutableString string]; w->body = [NSMutableString string];
    w->fontNames = [NSMutableArray array]; w->colorKeys = [NSMutableArray array];
    w->state = (State){ .font = -1 };
    NSString *s = string.string;
    for (NSUInteger at = 0; at < s.length; ) {
        NSUInteger next;
        [s getLineStart:NULL end:&next contentsEnd:NULL forRange:NSMakeRange(at, 0)];
        NSString *words = ParagraphWords([string attribute:@"NSParagraphStyle" atIndex:at effectiveRange:NULL]);
        if (![words isEqualToString:w->paragraph]) {
            [w->body appendString:w->paragraph ? @"\\pard" : @""];
            if (w->paragraph) [w->body deleteCharactersInRange:NSMakeRange(w->body.length - 5, 5)];
            [w->body appendString:words];
            w->paragraph = words;
            w->pendingColor = YES;
        }
        for (NSUInteger i = at; i < next; ) {
            NSRange run;
            NSDictionary *a = [string attributesAtIndex:i longestEffectiveRange:&run inRange:NSMakeRange(i, next - i)];
            id link = a[@"NSLink"];
            if (link) {
                NSString *url = [link isKindOfClass:[NSURL class]] ? [link absoluteString] : [link description];
                [w->body appendFormat:@"{\\field{\\*\\fldinst{HYPERLINK \"%@\"}}{\\fldrslt ", url];
                State saved = w->state;
                WriteRun(w, a, [s substringWithRange:run]);
                w->state = saved;
                [w->body appendString:@"}}"];
            } else
                WriteRun(w, a, [s substringWithRange:run]);
            i = NSMaxRange(run);
        }
        at = next;
    }
    NSMutableString *out = [NSMutableString stringWithFormat:@"{\\rtf1\\ansi\\ansicpg1252\\cocoartf%ld\n\\cocoatextscaling0\\cocoaplatform0{\\fonttbl", CocoaVersion()];
    [out appendFormat:@"%@}\n{\\colortbl;\\red255\\green255\\blue255;%@}\n{\\*\\expandedcolortbl;;%@}\n%@}", w->fonts, w->colors, w->expanded, w->body];
    return [out dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:YES];
}

/* MARK: reading */

typedef enum { Body, Skip, FontTable, ColorTable, ExpandedColors, Instruction } Destination;

@interface UIFRTFState : NSObject <NSCopying> {
@public
    Destination destination;
    int font, size, fg, bg, underline, strike, superscript, baseline, unicodeSkip;
    BOOL bold, italic, shadow;
    long shadx, shady, shadr, shado; int shadc;
    CGFloat kern;
    long li, fi, ri, sl, slmult, slmax, leading, sb, sa, deftab;
    NSTextAlignment align;
    NSArray *tabs;
    NSTextAlignment tabAlign;
    NSString *link;
}
@end
@implementation UIFRTFState
- (id)copyWithZone:(NSZone *)zone {
    UIFRTFState *s = [UIFRTFState new];
    s->destination = destination; s->font = font; s->size = size; s->fg = fg; s->bg = bg; s->underline = underline; s->strike = strike;
    s->superscript = superscript; s->baseline = baseline; s->unicodeSkip = unicodeSkip; s->bold = bold; s->italic = italic; s->shadow = shadow;
    s->shadx = shadx; s->shady = shady; s->shadr = shadr; s->shado = shado; s->shadc = shadc; s->kern = kern;
    s->li = li; s->fi = fi; s->ri = ri; s->sl = sl; s->slmult = slmult; s->slmax = slmax; s->leading = leading; s->sb = sb; s->sa = sa; s->deftab = deftab;
    s->align = align; s->tabs = tabs; s->tabAlign = tabAlign; s->link = link;
    return s;
}
- (void)paragraphDefaults {
    li = fi = ri = sl = slmult = slmax = leading = sb = sa = deftab = 0;
    align = NSTextAlignmentLeft; tabAlign = NSTextAlignmentLeft; tabs = @[];
}
- (void)characterDefaults {
    size = 24; fg = bg = underline = strike = superscript = baseline = 0; bold = italic = shadow = NO; kern = 0;
}
@end

static NSParagraphStyle *StyleOf(UIFRTFState *s, long textWidth) {
    NSMutableParagraphStyle *p = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
    p.alignment = s->align;
    p.tabStops = s->tabs;
    p.defaultTabInterval = s->deftab / 20.0;
    p.headIndent = s->li / 20.0;
    p.firstLineHeadIndent = (s->li + s->fi) / 20.0;
    if (s->ri) p.tailIndent = (textWidth - s->ri) / 20.0;
    if (s->slmult) p.lineHeightMultiple = s->sl / 240.0;
    else if (s->sl) p.minimumLineHeight = s->sl / 20.0;
    p.maximumLineHeight = s->slmax / 20.0;
    p.lineSpacing = s->leading / 20.0;
    p.paragraphSpacingBefore = s->sb / 20.0;
    p.paragraphSpacing = s->sa / 20.0;
    return p;
}

static id MakeColor(NSDictionary *c) {
    if (!c) return nil;
    Class color = NSClassFromString(@"NSColor");
    CGFloat r = [c[@"r"] doubleValue], g = [c[@"g"] doubleValue], b = [c[@"b"] doubleValue], a = c[@"a"] ? [c[@"a"] doubleValue] : 1;
    return [c[@"srgb"] boolValue] ? [color colorWithSRGBRed:r green:g blue:b alpha:a] : [color colorWithCalibratedRed:r green:g blue:b alpha:a];
}

static NSDictionary *AttributesOf(UIFRTFState *s, NSDictionary *fonts, NSArray *colors, long textWidth) {
    NSMutableDictionary *a = [NSMutableDictionary dictionary];
    NSString *name = fonts[@(s->font)] ?: @"Helvetica";
    CGFloat size = s->size / 2.0;
    CTFontRef font = CTFontCreateWithName((__bridge CFStringRef)name, size, NULL);
    CTFontSymbolicTraits want = (s->bold ? kCTFontTraitBold : 0) | (s->italic ? kCTFontTraitItalic : 0);
    if (want && (CTFontGetSymbolicTraits(font) & want) != want) {
        CTFontRef other = CTFontCreateCopyWithSymbolicTraits(font, size, NULL, want, want);
        if (other) { CFRelease(font); font = other; }
    }
    /* NSFont where AppKit or UIFoundation has it, the CTFont itself otherwise (they are the same object on Apple's) */
    id nsfont = [NSClassFromString(@"NSFont") fontWithName:CFBridgingRelease(CTFontCopyPostScriptName(font)) size:size];
    a[@"NSFont"] = nsfont ?: (__bridge id)font;
    CFRelease(font);
    a[@"NSParagraphStyle"] = StyleOf(s, textWidth);
    id color;
    if (s->fg > 0 && s->fg < (int)colors.count && (color = MakeColor(colors[s->fg] == NSNull.null ? nil : colors[s->fg]))) a[@"NSColor"] = color;
    if (s->bg > 1 && s->bg < (int)colors.count && (color = MakeColor(colors[s->bg] == NSNull.null ? nil : colors[s->bg]))) a[@"NSBackgroundColor"] = color;
    if (s->underline) a[@"NSUnderline"] = @(s->underline);
    if (s->strike) {
        a[@"NSStrikethrough"] = @1;
        if ((color = MakeColor(@{@"r": @0, @"g": @0, @"b": @0}))) a[@"NSStrikethroughColor"] = color;
    }
    if (s->superscript) a[@"NSSuperScript"] = @(s->superscript);
    if (s->baseline) a[@"NSBaselineOffset"] = @(s->baseline / 2.0);
    if (s->kern != 0) a[@"NSKern"] = @(s->kern);
    if (s->shadow) {
        NSShadow *shadow = [NSShadow new];
        shadow.shadowOffset = CGSizeMake(s->shadx / 20.0, s->shady / 20.0);
        shadow.shadowBlurRadius = s->shadr / 20.0;
        if (s->shadc > 0 && s->shadc < (int)colors.count && colors[s->shadc] != NSNull.null) {
            NSMutableDictionary *c = [colors[s->shadc] mutableCopy];
            c[@"a"] = @(s->shado / 255.0);
            shadow.shadowColor = MakeColor(c);
        }
        a[@"NSShadow"] = shadow;
    }
    if (s->link) a[@"NSLink"] = [NSURL URLWithString:s->link] ?: (id)s->link;
    return a;
}

static NSAttributedString *Read(NSData *data) {
    const uint8_t *p = data.bytes, *end = p + data.length;
    if (data.length < 6 || memcmp(p, "{\\rtf", 5)) return nil;
    NSMutableAttributedString *out = [NSMutableAttributedString new];
    NSMutableArray *stack = [NSMutableArray array], *colors = [NSMutableArray array];
    NSMutableDictionary *fonts = [NSMutableDictionary dictionary];
    NSMutableString *pending = [NSMutableString string], *collected = [NSMutableString string];
    NSMutableDictionary *color = [NSMutableDictionary dictionary];
    __block UIFRTFState *s = [UIFRTFState new];
    s->unicodeSkip = 1; [s paragraphDefaults]; [s characterDefaults];
    long paper = 12240, leftMargin = 1800, rightMargin = 1800;
    __block long textWidth = 8640;
    NSString *link = nil;
    int skip = 0, expanded = 0;
    BOOL star = NO;

    void (^flush)(void) = ^{
        if (!pending.length) return;
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:pending attributes:AttributesOf(s, fonts, colors, textWidth)]];
        [pending setString:@""];
    };
    void (^put)(unichar) = ^(unichar c) {
        if (s->destination == Body) [pending appendFormat:@"%C", c];
        else if (s->destination == FontTable) {
            if (c != ';') [collected appendFormat:@"%C", c];
            else { fonts[@(s->font)] = [collected stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; [collected setString:@""]; }
        } else if (s->destination == Instruction) [collected appendFormat:@"%C", c];
    };

    while (p < end) {
        uint8_t c = *p++;
        if (c == '{') { flush(); [stack addObject:s]; s = [s copy]; skip = 0; continue; }
        if (c == '}') {
            flush();
            if (s->destination == Instruction) {
                NSArray *parts = [collected componentsSeparatedByString:@"\""];
                if (parts.count > 2 && [parts[0] rangeOfString:@"HYPERLINK"].length) link = parts[1];
                [collected setString:@""];
            }
            if (!stack.count) break;
            s = stack.lastObject; [stack removeLastObject];
            continue;
        }
        if (c == '\r' || c == '\n') continue;
        if (c != '\\') {
            if (skip) { skip--; continue; }
            if (s->destination == ColorTable && c == ';') {
                [colors addObject:color.count ? [color copy] : NSNull.null];
                [color removeAllObjects];
            } else if (s->destination == ExpandedColors && c == ';') expanded++;
            else put(c);
            continue;
        }
        if (p >= end) break;
        c = *p++;
        if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'))) {
            if (c == '\'' && end - p >= 2) {
                char hex[3] = { (char)p[0], (char)p[1], 0 };
                p += 2;
                if (skip) { skip--; continue; }
                uint8_t byte = (uint8_t)strtol(hex, NULL, 16);
                NSString *one = [[NSString alloc] initWithBytes:&byte length:1 encoding:NSWindowsCP1252StringEncoding];
                if (one.length) put([one characterAtIndex:0]);
            } else if (c == '*') star = YES;
            else if (c == '\n' || c == '\r') { put('\n'); flush(); }
            else if (c == '~') put(0xA0);
            else put(c);
            continue;
        }
        char word[32] = { (char)c };
        int n = 1;
        while (p < end && ((*p >= 'a' && *p <= 'z') || (*p >= 'A' && *p <= 'Z'))) { if (n < 31) word[n++] = (char)*p; p++; }
        BOOL has = NO, minus = p < end && *p == '-';
        if (minus) p++;
        long v = 0;
        while (p < end && *p >= '0' && *p <= '9') { v = v * 10 + (*p++ - '0'); has = YES; }
        if (minus) v = -v;
        if (p < end && *p == ' ') p++;
        BOOL on = !has || v != 0;
#define IS(w) (!strcmp(word, w))
        if (IS("u")) { put((unichar)v); skip = s->unicodeSkip; star = NO; continue; }
        if (IS("uc")) { s->unicodeSkip = (int)v; continue; }
        flush();
        if (IS("fonttbl")) s->destination = FontTable;
        else if (IS("colortbl")) s->destination = ColorTable;
        else if (IS("expandedcolortbl")) { s->destination = ExpandedColors; expanded = 0; }
        else if (IS("fldinst")) s->destination = Instruction;
        else if (IS("fldrslt")) { s->link = link; link = nil; }
        else if (IS("field")) ;
        else if (IS("info") || IS("stylesheet") || IS("pict") || IS("header") || IS("footer") || IS("listtable") || IS("listoverridetable") || (star && s->destination == Body)) s->destination = Skip;
        else if (IS("cssrgb") || IS("csgenericrgb") || IS("csgray")) {
            if (expanded < (int)colors.count && s->destination == ExpandedColors && colors[expanded] != NSNull.null) {
                NSMutableDictionary *d = [colors[expanded] mutableCopy];
                d[@"srgb"] = @(IS("cssrgb"));
                d[@"exact"] = @0;
                colors[expanded] = d;
            }
        } else if (IS("c") && s->destination == ExpandedColors) {
            if (expanded < (int)colors.count && colors[expanded] != NSNull.null && colors[expanded][@"exact"]) {
                NSMutableDictionary *d = [colors[expanded] mutableCopy];
                int k = [d[@"exact"] intValue];
                if (k < 4) d[@[@"r", @"g", @"b", @"a"][k]] = @(v / 100000.0);
                d[@"exact"] = @(k + 1);
                colors[expanded] = d;
            }
        }
        else if (IS("red")) color[@"r"] = @(v / 255.0);
        else if (IS("green")) color[@"g"] = @(v / 255.0);
        else if (IS("blue")) color[@"b"] = @(v / 255.0);
        else if (IS("paperw")) { paper = v; textWidth = paper - leftMargin - rightMargin; }
        else if (IS("margl")) { leftMargin = v; textWidth = paper - leftMargin - rightMargin; }
        else if (IS("margr")) { rightMargin = v; textWidth = paper - leftMargin - rightMargin; }
        else if (IS("par") || IS("sect")) put('\n');
        else if (IS("line")) put(0x2028);
        else if (IS("tab")) put('\t');
        else if (IS("emdash")) put(0x2014);
        else if (IS("endash")) put(0x2013);
        else if (IS("lquote")) put(0x2018);
        else if (IS("rquote")) put(0x2019);
        else if (IS("ldblquote")) put(0x201C);
        else if (IS("rdblquote")) put(0x201D);
        else if (IS("bullet")) put(0x2022);
        else if (IS("pard")) [s paragraphDefaults];
        else if (IS("plain")) [s characterDefaults];
        else if (IS("f")) s->font = (int)v;
        else if (IS("fs")) s->size = (int)v;
        else if (IS("b")) s->bold = on;
        else if (IS("i")) s->italic = on;
        else if (IS("cf")) s->fg = (int)v;
        else if (IS("cb")) s->bg = (int)v;
        else if (IS("ul")) s->underline = on ? 1 : 0;
        else if (IS("uldb")) s->underline = on ? 9 : 0;
        else if (IS("ulth")) s->underline = on ? 2 : 0;
        else if (IS("ulnone")) s->underline = 0;
        else if (IS("strike")) s->strike = on;
        else if (IS("super")) s->superscript = 1;
        else if (IS("sub")) s->superscript = -1;
        else if (IS("nosupersub")) s->superscript = 0;
        else if (IS("up")) s->baseline = has ? (int)v : 6;
        else if (IS("dn")) s->baseline = has ? (int)-v : -6;
        else if (IS("expnd")) s->kern = v / 4.0;
        else if (IS("expndtw")) s->kern = v / 20.0;
        else if (IS("shad")) s->shadow = on;
        else if (IS("shadx")) s->shadx = v;
        else if (IS("shady")) s->shady = v;
        else if (IS("shadr")) s->shadr = v;
        else if (IS("shado")) s->shado = v;
        else if (IS("shadc")) s->shadc = (int)v;
        else if (IS("tqc")) s->tabAlign = NSTextAlignmentCenter;
        else if (IS("tqr")) s->tabAlign = NSTextAlignmentRight;
        else if (IS("tx")) {
            s->tabs = [s->tabs arrayByAddingObject:[[NSTextTab alloc] initWithTextAlignment:s->tabAlign location:v / 20.0 options:@{}]];
            s->tabAlign = NSTextAlignmentLeft;
        }
        else if (IS("li")) s->li = v;
        else if (IS("fi")) s->fi = v;
        else if (IS("ri")) s->ri = v;
        else if (IS("sl")) s->sl = v;
        else if (IS("slmult")) s->slmult = v;
        else if (IS("slmaximum")) s->slmax = v;
        else if (IS("slleading")) s->leading = v;
        else if (IS("sb")) s->sb = v;
        else if (IS("sa")) s->sa = v;
        else if (IS("pardeftab")) s->deftab = v;
        else if (IS("ql")) s->align = NSTextAlignmentLeft;
        else if (IS("qc")) s->align = NSTextAlignmentCenter;
        else if (IS("qr")) s->align = NSTextAlignmentRight;
        else if (IS("qj")) s->align = NSTextAlignmentJustified;
        star = NO;
    }
    flush();
    return out;
}

@implementation NSAttributedString (NSAttributedStringDocumentFormats)
- (instancetype)initWithRTF:(NSData *)data documentAttributes:(NSDictionary<NSAttributedStringDocumentAttributeKey, id> * _Nullable __autoreleasing * _Nullable)attributes {
    NSAttributedString *s = Read(data);
    if (!s) return nil;
    if (attributes) *attributes = @{@"DocumentType": @"NSRTF"};
    return [self initWithAttributedString:s];
}
- (instancetype)initWithData:(NSData *)data options:(NSDictionary *)options documentAttributes:(NSDictionary<NSAttributedStringDocumentAttributeKey, id> * _Nullable __autoreleasing * _Nullable)attributes error:(NSError **)error {
    NSString *type = options[@"DocumentType"];
    if ((!type || [type isEqualToString:@"NSRTF"]) && data.length >= 5 && !memcmp(data.bytes, "{\\rtf", 5)) return [self initWithRTF:data documentAttributes:attributes];
    NSString *text = !type || [type isEqualToString:@"NSPlainText"] ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
    if (!text) {
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError userInfo:nil];
        return nil;
    }
    if (attributes) *attributes = @{@"DocumentType": @"NSPlainText"};
    return [self initWithString:text];
}
- (NSData *)RTFFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes {
    return Write([self attributedSubstringFromRange:range]);
}
- (NSData *)dataFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes error:(NSError **)error {
    NSString *type = attributes[@"DocumentType"];
    if ([type isEqualToString:@"NSRTF"]) return [self RTFFromRange:range documentAttributes:attributes];
    if ([type isEqualToString:@"NSPlainText"] || !type) return [[self.string substringWithRange:range] dataUsingEncoding:NSUTF8StringEncoding];
    if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil];
    return nil;
}
@end
