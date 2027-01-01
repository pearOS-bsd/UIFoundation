/* UIFTypesetter.m -- line fragments over CoreText, with Apple's line metrics.  BSD-2-Clause, compiled with ARC.
 * Line height (decompiled: -[__NSFontExtraData initWithFont:], _NSMeasureDefaultLineHeight): ascender and descender are rounded apart;
 * a font without leading whose accented capitals leave the font's box gets 20 % of that height more above; the system font up to 21 pt
 * rounds its descender up when the font leading is not used.  The rest is from test/stringdraw_probe.m run on Apple's. */
#import "UIFTypesetter.h"
#import "NSParagraphStyle.h"
#import "NSTextTab.h"
#import "NSTextAttachment.h"
#import "NSShadow.h"

@interface NSObject (UIFColor)
- (CGColorRef)CGColor;
- (CGSize)size;
- (CGImageRef)CGImageForProposedRect:(CGRect *)rect context:(id)context hints:(NSDictionary *)hints;
@end

/* where an attachment goes, from the baseline: its bounds, the size of its image when they are empty; 1 wide without contents */
static CGRect AttachmentBounds(NSTextAttachment *a) {
    if (!a.contents && !a.image && !a.fileWrapper) return CGRectMake(0, 0, 1, 0);
    CGRect r = a.bounds;
    if (CGRectIsEmpty(r) && [a.image respondsToSelector:@selector(size)]) r.size = [a.image size];
    return r;
}
static void DelegateFree(void *p) { free(p); }
static CGFloat DelegateAscent(void *p) { CGRect *r = p; return MAX(CGRectGetMaxY(*r), 0); }
static CGFloat DelegateDescent(void *p) { CGRect *r = p; return MAX(-r->origin.y, 0); }
static CGFloat DelegateWidth(void *p) { CGRect *r = p; return r->size.width; }

static BOOL LeavesItsBox(CTFontRef font, CGFloat ascent, CGFloat descent, CGFloat leading) {
    CTFontTableTag stat = 'STAT';
    CFArrayRef tags = CTFontCopyAvailableTables(font, kCTFontTableOptionNoOptions);
    BOOL has = tags && CFArrayContainsValue(tags, CFRangeMake(0, CFArrayGetCount(tags)), (const void *)(uintptr_t)stat);
    if (tags) CFRelease(tags);
    if (has) return NO;
    CGRect box = CTFontGetBoundingBox(font);
    if (!(CGRectGetMaxY(box) > ascent || CGRectGetMinY(box) < -(leading + descent))) return NO;
    UniChar c = 0xC0; CGGlyph g = 0;
    if (!CTFontGetGlyphsForCharacters(font, &c, &g, 1)) return NO;
    box = CTFontGetBoundingRectsForGlyphs(font, kCTFontOrientationDefault, &g, NULL, 1);
    return CGRectGetMaxY(box) > ascent || CGRectGetMinY(box) < -descent;
}

void UIFFontLineMetrics(CTFontRef font, BOOL usesFontLeading, CGFloat *ascent, CGFloat *descent, CGFloat *leading) {
    CGFloat a = CTFontGetAscent(font), d = CTFontGetDescent(font), l = CTFontGetLeading(font);
    CGFloat up = floor(a + 0.5), down = floor(d + 0.5), gap = l > 0 ? floor(l + 0.5) : 0;
    NSString *name = CFBridgingRelease(CTFontCopyPostScriptName(font));
    if ([name hasPrefix:@"."]) {        /* the system font */
        if (!usesFontLeading && gap == 0 && CTFontGetSize(font) <= 21) down = ceil(d - 1e-4);
    } else if (gap == 0 && LeavesItsBox(font, a, d, l))
        up += floor(0.2 * (up + down) + 0.5);
    *ascent = up; *descent = down; *leading = usesFontLeading && l > 0 ? l : 0;
}

/* attributes as CoreText wants them: colour as a CGColor, the font, the paragraph direction and tab stops */
static NSAttributedString *ForCoreText(NSAttributedString *string) {
    NSMutableAttributedString *m = [string mutableCopy];
    CTFontRef fallback = CTFontCreateWithName(CFSTR("Helvetica"), 12, NULL);
    CGColorRef black = CGColorCreateGenericGray(0, 1);
    [string enumerateAttributesInRange:NSMakeRange(0, string.length) options:0 usingBlock:^(NSDictionary *a, NSRange r, BOOL *stop) {
        if (!a[@"NSFont"]) [m addAttribute:@"NSFont" value:(__bridge id)fallback range:r];
        id color = a[@"NSColor"];
        CGColorRef cg = [color respondsToSelector:@selector(CGColor)] ? [(id)color CGColor] : black;
        [m addAttribute:(__bridge NSString *)kCTForegroundColorAttributeName value:(__bridge id)cg range:r];
        NSTextAttachment *attachment = a[@"NSAttachment"];
        for (NSUInteger i = r.location; attachment && i < NSMaxRange(r); i++) {
            if ([string.string characterAtIndex:i] != 0xFFFC) continue;
            CGRect *bounds = malloc(sizeof *bounds);
            *bounds = AttachmentBounds(attachment);
            CTRunDelegateCallbacks callbacks = { kCTRunDelegateVersion1, DelegateFree, DelegateAscent, DelegateDescent, DelegateWidth };
            [m addAttribute:(__bridge NSString *)kCTRunDelegateAttributeName value:CFBridgingRelease(CTRunDelegateCreate(&callbacks, bounds)) range:NSMakeRange(i, 1)];
        }
        NSParagraphStyle *p = a[@"NSParagraphStyle"];
        if (!p) return;
        NSMutableArray *tabs = [NSMutableArray array];
        for (NSTextTab *t in p.tabStops)
            [tabs addObject:CFBridgingRelease(CTTextTabCreate((CTTextAlignment)(t.alignment == NSTextAlignmentRight ? kCTTextAlignmentRight
                : t.alignment == NSTextAlignmentCenter ? kCTTextAlignmentCenter : kCTTextAlignmentLeft), t.location, NULL))];
        CFArrayRef array = (__bridge CFArrayRef)tabs;
        CGFloat interval = p.defaultTabInterval;
        CTWritingDirection direction = (CTWritingDirection)p.baseWritingDirection;
        CTParagraphStyleSetting settings[] = {
            { kCTParagraphStyleSpecifierTabStops, sizeof array, &array },
            { kCTParagraphStyleSpecifierDefaultTabInterval, sizeof interval, &interval },
            { kCTParagraphStyleSpecifierBaseWritingDirection, sizeof direction, &direction },
        };
        [m addAttribute:@"NSParagraphStyle" value:CFBridgingRelease(CTParagraphStyleCreate(settings, 3)) range:r];
    }];
    CGColorRelease(black);
    CFRelease(fallback);
    return m;
}

static CTLineRef LineOf(NSAttributedString *s) { return CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)s); }

static BOOL RightToLeftAtEnd(CTLineRef line) {
    BOOL rtl = NO;
    CFIndex at = -1;
    for (id run in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
        CTRunRef r = (__bridge CTRunRef)run;
        if (CTRunGetStringRange(r).location > at) { at = CTRunGetStringRange(r).location; rtl = (CTRunGetStatus(r) & kCTRunStatusRightToLeft) != 0; }
    }
    return rtl;
}

/* the rest of a paragraph on one line of the given width, with an ellipsis */
static CTLineRef Truncated(NSAttributedString *rest, CGFloat width, CTLineTruncationType type, BOOL more, BOOL tighten) {
    NSDictionary *a = rest.length ? [rest attributesAtIndex:type == kCTLineTruncationStart ? 0 : rest.length - 1 effectiveRange:NULL] : @{};
    NSAttributedString *dots = [[NSAttributedString alloc] initWithString:@"\u2026" attributes:a];
    if (more) {         /* text follows: the ellipsis stands for it even when this part fits */
        NSMutableAttributedString *m = [rest mutableCopy];
        [m appendAttributedString:dots];
        rest = m;
    }
    CTLineRef full = LineOf(rest);
    if (width <= 0 || CTLineGetTypographicBounds(full, NULL, NULL, NULL) <= width) return full;
    if (tighten) {      /* what does not fit is first set 3 % of the size tighter, then cut */
        NSMutableAttributedString *m = [rest mutableCopy];
        [rest enumerateAttribute:@"NSFont" inRange:NSMakeRange(0, rest.length) options:0 usingBlock:^(id font, NSRange r, BOOL *stop) {
            [m addAttribute:@"NSKern" value:@(-0.03 * CTFontGetSize((__bridge CTFontRef)font)) range:r];
        }];
        CFRelease(full);
        full = LineOf(m);
        if (CTLineGetTypographicBounds(full, NULL, NULL, NULL) <= width) return full;
    }
    CTLineRef token = LineOf(dots), cut = CTLineCreateTruncatedLine(full, width, type, token);
    CFRelease(token);
    if (!cut) return full;
    CFRelease(full);
    return cut;
}

static UIFLayout Layout(NSAttributedString *string, CGFloat width, CGFloat height, NSStringDrawingOptions options, NSUInteger maximumLines, const UIFFlow *flow);
UIFLayout UIFLayoutString(NSAttributedString *string, CGFloat width, CGFloat height, NSStringDrawingOptions options, NSUInteger maximumLines) {
    return Layout(string, width, height, options, maximumLines, NULL);
}
UIFLayout UIFLayoutFlow(NSAttributedString *string, const UIFFlow *flow, NSStringDrawingOptions options) {
    return Layout(string, flow->width - 2 * flow->padding, 0, options, 0, flow);
}
static UIFLayout Layout(NSAttributedString *string, CGFloat width, CGFloat height, NSStringDrawingOptions options, NSUInteger maximumLines, const UIFFlow *flow) {
    BOOL block = (options & NSStringDrawingUsesLineFragmentOrigin) != 0, fontLeading = (options & NSStringDrawingUsesFontLeading) != 0;
    NSUInteger length = string.length, capacity = 8, count = 0;
    UIFLine *lines = malloc(capacity * sizeof *lines);
    if (width >= CGFLOAT_MAX / 2 || width < 0) width = 0;
    if (height >= CGFLOAT_MAX / 2 || height < 0 || !block) height = 0;

    NSAttributedString *source = string;
    if (!length)        /* an empty string still has the height of a line */
        source = [[NSAttributedString alloc] initWithString:@" " attributes:nil];
    else if ([string attribute:@"UIFEmpty" atIndex:0 effectiveRange:NULL])
        length = 0;
    NSAttributedString *text = ForCoreText(source);
    NSString *chars = text.string;
    CTTypesetterRef typesetter = CTTypesetterCreateWithAttributedString((__bridge CFAttributedStringRef)text);
    NSUInteger end = chars.length, start = 0;
    CGFloat y = 0, pending = 0;
    BOOL paragraphStart = YES, done = NO, afterBreak = NO;
    NSParagraphStyle *style = nil;
    CGRect fragment = CGRectZero, remaining = CGRectZero;
    CGFloat rowTop = 0;

    while (!done && (start < end || afterBreak)) {
        NSUInteger lineStart = start, stopAt = start, next = start, contents = start;
        BOOL hard = NO;
        if (start < end) {
            if (paragraphStart) style = length ? [string attribute:@"NSParagraphStyle" atIndex:start effectiveRange:NULL] : nil;
            [chars getLineStart:NULL end:&next contentsEnd:&contents forRange:NSMakeRange(start, 0)];
            hard = next > contents;
            stopAt = contents;
        } else if (paragraphStart && end) {
            style = [string attribute:@"NSParagraphStyle" atIndex:length - 1 effectiveRange:NULL];
        }
        NSLineBreakMode mode = style.lineBreakMode;
        CGFloat indent = paragraphStart ? style.firstLineHeadIndent : style.headIndent;
        CGFloat tail = style.tailIndent;
        BOOL beside = flow && !CGRectIsEmpty(remaining);
        CGFloat gap = count && !beside ? pending + (paragraphStart ? style.paragraphSpacingBefore : 0) : 0;
        if (flow) {
            if (beside) {       /* the rest of the row is proposed again */
                CGRect rest = remaining;
                remaining = CGRectZero;
                fragment = flow->propose(rest, &remaining);
                if (CGRectIsEmpty(fragment)) { remaining = CGRectZero; beside = NO; gap = pending; }
            }
            if (!beside) {
                NSUInteger at = lineStart < end ? lineStart : end - 1;
                CGFloat a1, d1, l1;
                UIFFontLineMetrics((__bridge CTFontRef)[text attribute:@"NSFont" atIndex:at effectiveRange:NULL], fontLeading, &a1, &d1, &l1);
                remaining = CGRectZero;
                fragment = flow->propose(CGRectMake(0, y + gap, flow->width, a1 + d1), &remaining);
                if (CGRectIsEmpty(fragment)) break;
                rowTop = fragment.origin.y;
            }
            width = MAX(fragment.size.width - 2 * flow->padding, 1);
        }
        CGFloat right = width <= 0 ? 0 : tail > 0 ? tail : width + tail;
        CGFloat room = right > 0 ? MAX(right - indent, 1) : 0;

        NSUInteger used = stopAt - start;
        if (block && used && room > 0 && mode <= NSLineBreakByCharWrapping) {
            CFIndex n = mode == NSLineBreakByCharWrapping ? CTTypesetterSuggestClusterBreak(typesetter, start, room)
                                                          : CTTypesetterSuggestLineBreak(typesetter, start, room);
            if (n > 0 && (NSUInteger)n < used) used = n;
        }
        BOOL lastOfParagraph = start + used >= stopAt;
        NSUInteger following = lastOfParagraph ? next : start + used;

        /* metrics: the largest of the fonts of the line (not of the fonts CoreText substitutes) */
        CGFloat ascent = 0, descent = 0, leading = 0;
        NSUInteger probe = lineStart < end ? lineStart : end - 1;
        NSUInteger probeEnd = MAX(lineStart + used, probe + 1);
        for (NSUInteger i = probe; i < probeEnd; ) {
            NSRange run;
            NSDictionary *a = [text attributesAtIndex:i effectiveRange:&run];
            CGFloat a1, d1, l1, offset = [a[@"NSBaselineOffset"] doubleValue];
            UIFFontLineMetrics((__bridge CTFontRef)a[@"NSFont"], fontLeading, &a1, &d1, &l1);
            ascent = MAX(ascent, a1 + MAX(offset, 0));
            descent = MAX(descent, d1 + MAX(-offset, 0));
            leading = MAX(leading, l1);
            NSTextAttachment *attachment = a[@"NSAttachment"];
            if (attachment) {
                CGRect r = AttachmentBounds(attachment);
                ascent = MAX(ascent, CGRectGetMaxY(r));
                descent = MAX(descent, -r.origin.y);
            }
            i = NSMaxRange(run);
        }
        CGFloat h = ascent + descent;
        if (style.lineHeightMultiple > 0) h *= style.lineHeightMultiple;
        if (style.minimumLineHeight > 0) h = MAX(h, style.minimumLineHeight);
        if (style.maximumLineHeight > 0) h = MIN(h, style.maximumLineHeight);
        ascent += h - (ascent + descent);

        CGFloat top = flow ? rowTop : y + gap;
        if (height > 0 && count && top + ((options & UIFPartialLines) ? 0.001 : h) > height + 0.001) break;

        /* is this the last line there is room for, with text left over? */
        BOOL last = NO;
        if (maximumLines && count + 1 >= maximumLines && following < end) last = YES;
        if (height > 0 && following < end && top + 2 * h + style.lineSpacing > height + 0.001) last = YES;
        if (!block) last = NO, done = YES;

        CTLineRef line;
        NSAttributedString *piece = [text attributedSubstringFromRange:NSMakeRange(MIN(lineStart, end), lineStart < end ? used : 0)];
        if (last && (options & NSStringDrawingTruncatesLastVisibleLine)) {
            NSAttributedString *rest = [text attributedSubstringFromRange:NSMakeRange(lineStart, stopAt - lineStart)];
            line = Truncated(rest, room, mode == NSLineBreakByTruncatingHead ? kCTLineTruncationStart : mode == NSLineBreakByTruncatingMiddle ? kCTLineTruncationMiddle : kCTLineTruncationEnd, next < end, !style || style.allowsDefaultTighteningForTruncation);
            done = YES;
        } else if (mode >= NSLineBreakByTruncatingHead && room > 0) {
            line = Truncated(piece, room, mode == NSLineBreakByTruncatingHead ? kCTLineTruncationStart : mode == NSLineBreakByTruncatingMiddle ? kCTLineTruncationMiddle : kCTLineTruncationEnd, NO, style.allowsDefaultTighteningForTruncation);
        } else
            line = used ? CTTypesetterCreateLine(typesetter, CFRangeMake(lineStart, used)) : LineOf(piece);

        CGFloat full = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
        if (!length) full = 0;
        CGFloat visible = full - CTLineGetTrailingWhitespaceWidth(line);
        CGFloat x = indent, w = full;
        if (room > 0) {
            NSTextAlignment align = style ? style.alignment : NSTextAlignmentNatural;
            if (block && align == NSTextAlignmentCenter) x = indent + MAX(room - visible, 0) / 2;
            else if (block && align == NSTextAlignmentRight) x = indent + MAX(room - visible, 0);
            else if (block && align == NSTextAlignmentJustified && !lastOfParagraph) {
                CTLineRef j = CTLineCreateJustifiedLine(line, 1, room);
                if (j) { CFRelease(line); line = j; w = room; }
            }
            if (x == indent || (options & UIFLayoutManagerLines)) w = MIN(w, indent + room - x);      /* a centred or right line keeps its trailing space */
        }
        if (flow) x += fragment.origin.x;
        /* the white space at the end does not count on the last line of a text that wrapped, nor in right-to-left runs */
        if (w > visible && RightToLeftAtEnd(line)) w = visible;
        if (count == capacity) lines = realloc(lines, (capacity *= 2) * sizeof *lines);
        CGFloat before = paragraphStart && count ? style.paragraphSpacingBefore : 0;
        lines[count++] = (UIFLine){ line, NSMakeRange(MIN(lineStart, length), length ? following - lineStart : 0), x, top, w, ascent, h, leading,
            before, style.lineSpacing, lastOfParagraph ? style.paragraphSpacing : 0, fragment.origin.x, fragment.size.width };
        if (lastOfParagraph) remaining = CGRectZero;

        y = top + h + leading;
        pending = style.lineSpacing + (lastOfParagraph ? style.paragraphSpacing : 0);
        paragraphStart = lastOfParagraph;
        afterBreak = lastOfParagraph && hard && next >= end && start < end;
        start = following;
        if (!used && !hard && start >= end) break;
    }
    CFRelease(typesetter);
    /* the white space at the end does not count on the last line of a text of several lines */
    if (count > 1 && !(options & UIFLayoutManagerLines)) {
        UIFLine *last = &lines[count - 1];
        CGFloat visible = CTLineGetTypographicBounds(last->line, NULL, NULL, NULL) - CTLineGetTrailingWhitespaceWidth(last->line);
        last->width = MIN(last->width, MAX(visible, 0));
    }

    UIFLayout l = { lines, count, 0, 0, y };
    for (NSUInteger i = 0; i < count; i++) {
        l.minX = i ? MIN(l.minX, lines[i].x) : lines[i].x;
        l.maxX = i ? MAX(l.maxX, lines[i].x + lines[i].width) : lines[i].x + lines[i].width;
    }
    return l;
}

void UIFLayoutFree(UIFLayout *layout) {
    for (NSUInteger i = 0; i < layout->count; i++) CFRelease(layout->lines[i].line);
    free(layout->lines);
    layout->lines = NULL;
}

static void Decorate(CGContextRef c, CTLineRef line, CGPoint origin, CGFloat up) {
    for (id run in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
        CTRunRef r = (__bridge CTRunRef)run;
        NSDictionary *a = (__bridge NSDictionary *)CTRunGetAttributes(r);
        NSInteger under = [a[@"NSUnderline"] integerValue], strike = [a[@"NSStrikethrough"] integerValue];
        if (!under && !strike) continue;
        CTFontRef f = (__bridge CTFontRef)a[@"NSFont"];
        CGPoint p = CGPointZero;
        CTRunGetPositions(r, CFRangeMake(0, 1), &p);
        CGFloat w = CTRunGetTypographicBounds(r, CFRangeMake(0, 0), NULL, NULL, NULL);
        CGFloat t = MAX(1, floor(CTFontGetUnderlineThickness(f) + 0.5));
        CGContextSetFillColorWithColor(c, (__bridge CGColorRef)a[(__bridge NSString *)kCTForegroundColorAttributeName]);
        if (under) CGContextFillRect(c, CGRectMake(origin.x + p.x, origin.y + up * (floor(CTFontGetUnderlinePosition(f)) - t), w, up * t));
        if (strike) CGContextFillRect(c, CGRectMake(origin.x + p.x, origin.y + up * floor(CTFontGetXHeight(f) / 2), w, up * t));
    }
}

void UIFDrawLine(CGContextRef c, CTLineRef line, CGPoint p, BOOL flipped, BOOL background, CGFloat below, CGFloat height) {
    CGFloat up = flipped ? -1 : 1;
    CGContextSaveGState(c);
    CGContextSetTextMatrix(c, CGAffineTransformMakeScale(1, up));
    for (id run in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
        CTRunRef r = (__bridge CTRunRef)run;
        NSDictionary *a = (__bridge NSDictionary *)CTRunGetAttributes(r);
        if (!background) {
            NSShadow *shadow = a[@"NSShadow"];
            CGContextSaveGState(c);
            if (shadow) CGContextSetShadowWithColor(c, shadow.shadowOffset, shadow.shadowBlurRadius,
                [shadow.shadowColor respondsToSelector:@selector(CGColor)] ? [(id)shadow.shadowColor CGColor] : NULL);
            NSTextAttachment *attachment = a[@"NSAttachment"];
            id image = attachment.image;
            if (attachment && [image respondsToSelector:@selector(CGImageForProposedRect:context:hints:)]) {
                CGPoint at = CGPointZero;
                CTRunGetPositions(r, CFRangeMake(0, 1), &at);
                CGRect b = AttachmentBounds(attachment);
                CGImageRef cg = [image CGImageForProposedRect:NULL context:nil hints:nil];
                /* images are drawn bottom up: turn the context over around the attachment in a flipped one */
                CGContextTranslateCTM(c, p.x + at.x + b.origin.x, p.y + up * b.origin.y);
                CGContextScaleCTM(c, 1, up);
                if (cg) CGContextDrawImage(c, CGRectMake(0, 0, b.size.width, b.size.height), cg);
            } else if (!attachment) {
                CGContextSetTextPosition(c, p.x, p.y);
                CTRunDraw(r, c, CFRangeMake(0, 0));
            }
            CGContextRestoreGState(c);
            continue;
        }
        id color = a[@"NSBackgroundColor"];
        if (![color respondsToSelector:@selector(CGColor)]) continue;
        CGPoint at = CGPointZero;
        CTRunGetPositions(r, CFRangeMake(0, 1), &at);
        CGContextSetFillColorWithColor(c, [(id)color CGColor]);
        CGContextFillRect(c, CGRectMake(p.x + at.x, p.y - up * below, CTRunGetTypographicBounds(r, CFRangeMake(0, 0), NULL, NULL, NULL), up * height));
    }
    if (!background) Decorate(c, line, p, up);
    CGContextRestoreGState(c);
}
