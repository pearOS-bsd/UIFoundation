/* RTFD, and lists and tables in RTF and layout.  Built against the AppKit headers and linked with AppKit (Apple's) or with our libUIFoundation.dylib only (-DOURS); same output. */
#import <AppKit/AppKit.h>

static const char *R(NSRect r) { static char b[4][96]; static int i; i = (i + 1) % 4; snprintf(b[i], 96, "{%.6g %.6g %.6g %.6g}", r.origin.x, r.origin.y, r.size.width, r.size.height); return b[i]; }
static void Print(NSData *d) { fwrite(d.bytes, 1, d.length, stdout); printf("\n"); }

static void Runs(NSAttributedString *s) {
    printf("  string '%s' length %lu\n", [[[s.string stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"] stringByReplacingOccurrencesOfString:@"\t" withString:@"\\t"] UTF8String], s.length);
    [s enumerateAttributesInRange:NSMakeRange(0, s.length) options:0 usingBlock:^(NSDictionary *a, NSRange r, BOOL *stop) {
        NSParagraphStyle *p = a[NSParagraphStyleAttributeName];
        NSTextAttachment *t = a[NSAttachmentAttributeName];
        printf("  run %lu,%lu", r.location, r.length);
        for (NSTextList *l in p.textLists) printf(" list %s %lu %ld", l.markerFormat.UTF8String, (unsigned long)l.listOptions, (long)l.startingItemNumber);
        for (NSTextTableBlock *b in p.textBlocks) {
            printf(" cell %ld,%ld span %ld,%ld columns %lu", (long)b.startingRow, (long)b.startingColumn, (long)b.rowSpan, (long)b.columnSpan, (unsigned long)b.table.numberOfColumns);
            for (int layer = -1; layer <= 1; layer++) printf(" w%d %g %g %g %g", layer, [b widthForLayer:layer edge:NSRectEdgeMinX], [b widthForLayer:layer edge:NSRectEdgeMinY],
                                                             [b widthForLayer:layer edge:NSRectEdgeMaxX], [b widthForLayer:layer edge:NSRectEdgeMaxY]);
            printf(" content %g type %lu", b.contentWidth, (unsigned long)b.contentWidthValueType);
        }
        if (p && (p.headIndent || p.firstLineHeadIndent || p.tabStops.count != 12)) printf(" indent %g %g tabs %lu", p.firstLineHeadIndent, p.headIndent, p.tabStops.count);
        if (t) printf(" attachment '%s' %lu bounds %s", t.fileWrapper.preferredFilename.UTF8String, t.fileWrapper.regularFileContents.length, R(t.bounds));
        printf("\n");
    }];
}

static void Layout(NSAttributedString *s) {
    NSTextStorage *ts = [[NSTextStorage alloc] initWithAttributedString:s];
    NSLayoutManager *lm = [NSLayoutManager new];
    NSTextContainer *tc = [[NSTextContainer alloc] initWithSize:NSMakeSize(300, 1000)];
    [lm addTextContainer:tc];
    [ts addLayoutManager:lm];
    [lm ensureLayoutForTextContainer:tc];
    printf("  glyphs %lu used %s\n", lm.numberOfGlyphs, R([lm usedRectForTextContainer:tc]));
    for (NSUInteger g = 0; g < lm.numberOfGlyphs; ) {
        NSRange line;
        NSRect f = [lm lineFragmentRectForGlyphAtIndex:g effectiveRange:&line], u = [lm lineFragmentUsedRectForGlyphAtIndex:g effectiveRange:NULL];
        NSPoint a = [lm locationForGlyphAtIndex:line.location];
        printf("  line %lu,%lu frag %s used %s first %.6g %.6g\n", line.location, line.length, R(f), R(u), a.x, a.y);
        if (!line.length) break;
        g = NSMaxRange(line);
    }
}

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IONBF, 0);
    NSFont *helv = [NSFont fontWithName:@"Helvetica" size:12];
    NSDictionary *plain = @{NSFontAttributeName: helv};

    for (NSString *format in @[NSTextListMarkerDisc, @"{decimal}.", NSTextListMarkerHyphen, @"({lower-alpha})", @"{upper-roman}."]) {
        printf("== list %s\n", format.UTF8String);
        NSTextList *list = [[NSTextList alloc] initWithMarkerFormat:format options:0];
        printf("  markers '%s' '%s' '%s'\n", [list markerForItemNumber:1].UTF8String, [list markerForItemNumber:4].UTF8String, [list markerForItemNumber:27].UTF8String);
        NSMutableParagraphStyle *p = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
        p.textLists = @[list]; p.headIndent = 36; p.firstLineHeadIndent = 0;
        p.tabStops = @[[[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft location:11 options:@{}], [[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentNatural location:36 options:@{}]];
        NSString *text = [NSString stringWithFormat:@"\t%@\tfirst item\n\t%@\tsecond item which is long enough that it wraps onto the following line of the container\n",
                          [list markerForItemNumber:1], [list markerForItemNumber:2]];
        NSAttributedString *s = [[NSAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: helv, NSParagraphStyleAttributeName: p}];
        NSData *d = [s RTFFromRange:NSMakeRange(0, s.length) documentAttributes:@{}];
        Print(d);
        NSAttributedString *back = [[NSAttributedString alloc] initWithRTF:d documentAttributes:NULL];
        Runs(back);
        Layout(s);
    }
    {
        printf("== nested list\n");
        NSTextList *outer = [[NSTextList alloc] initWithMarkerFormat:@"{decimal}." options:0], *inner = [[NSTextList alloc] initWithMarkerFormat:NSTextListMarkerCircle options:0];
        outer.startingItemNumber = 3;
        NSMutableAttributedString *s = [NSMutableAttributedString new];
        NSMutableParagraphStyle *p = [NSParagraphStyle.defaultParagraphStyle mutableCopy], *q;
        p.textLists = @[outer]; p.headIndent = 36;
        q = [p mutableCopy]; q.textLists = @[outer, inner]; q.headIndent = 72;
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:@"\t3.\tone\n" attributes:@{NSFontAttributeName: helv, NSParagraphStyleAttributeName: p}]];
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:@"\t\u25e6\tinside\n" attributes:@{NSFontAttributeName: helv, NSParagraphStyleAttributeName: q}]];
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:@"\t4.\ttwo\nafter" attributes:@{NSFontAttributeName: helv, NSParagraphStyleAttributeName: p}]];
        NSData *d = [s RTFFromRange:NSMakeRange(0, s.length) documentAttributes:@{}];
        Print(d);
        Runs([[NSAttributedString alloc] initWithRTF:d documentAttributes:NULL]);
        printf("  ranges %lu,%lu item %ld %ld\n", [s rangeOfTextList:outer atIndex:10].location, [s rangeOfTextList:outer atIndex:10].length,
               (long)[s itemNumberInTextList:outer atIndex:10], (long)[s itemNumberInTextList:outer atIndex:18]);
    }
    for (int variant = 0; variant < 2; variant++) {
        printf("== table %d\n", variant);
        NSTextTable *table = [NSTextTable new];
        table.numberOfColumns = 2;
        NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:@"before\n" attributes:plain];
        for (int row = 0; row < 2; row++)
            for (int col = 0; col < 2; col++) {
                NSTextTableBlock *b = [[NSTextTableBlock alloc] initWithTable:table startingRow:row rowSpan:1 startingColumn:col columnSpan:1];
                if (variant) {
                    [b setWidth:1 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockBorder];
                    [b setWidth:4 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockPadding];
                    [b setContentWidth:col ? 60 : 40 type:NSTextBlockPercentageValueType];
                }
                NSMutableParagraphStyle *p = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
                p.textBlocks = @[b];
                NSString *text = row == 1 && col == 1 ? @"a longer cell whose text wraps inside the cell\n" : [NSString stringWithFormat:@"r%dc%d\n", row, col];
                [s appendAttributedString:[[NSAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: helv, NSParagraphStyleAttributeName: p}]];
            }
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:@"after\n" attributes:plain]];
        NSData *d = [s RTFFromRange:NSMakeRange(0, s.length) documentAttributes:@{}];
        Print(d);
        Runs([[NSAttributedString alloc] initWithRTF:d documentAttributes:NULL]);
        Layout(s);
        printf("  table range %lu,%lu block %lu,%lu\n", [s rangeOfTextTable:table atIndex:8].location, [s rangeOfTextTable:table atIndex:8].length,
               [s rangeOfTextBlock:((NSParagraphStyle *)[s attribute:NSParagraphStyleAttributeName atIndex:8 effectiveRange:NULL]).textBlocks[0] atIndex:8].location,
               [s rangeOfTextBlock:((NSParagraphStyle *)[s attribute:NSParagraphStyleAttributeName atIndex:8 effectiveRange:NULL]).textBlocks[0] atIndex:8].length);
    }
    {
        printf("== rtfd\n");
        NSFileWrapper *file = [[NSFileWrapper alloc] initRegularFileWithContents:[@"hello attachment" dataUsingEncoding:NSUTF8StringEncoding]];
        file.preferredFilename = @"note.txt";
        NSTextAttachment *t = [[NSTextAttachment alloc] initWithFileWrapper:file];
        NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:@"see " attributes:plain];
        [s appendAttributedString:[NSAttributedString attributedStringWithAttachment:t]];
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:@" and " attributes:plain]];
        NSFileWrapper *twin = [[NSFileWrapper alloc] initRegularFileWithContents:[@"second" dataUsingEncoding:NSUTF8StringEncoding]];
        twin.preferredFilename = @"note.txt";
        [s appendAttributedString:[NSAttributedString attributedStringWithAttachment:[[NSTextAttachment alloc] initWithFileWrapper:twin]]];
        NSRange all = NSMakeRange(0, s.length);
        printf("  contains %d\n", s.containsAttachments);
        printf("  rtf: "); Print([s RTFFromRange:all documentAttributes:@{}]);
        NSFileWrapper *w = [s RTFDFileWrapperFromRange:all documentAttributes:@{}];
        printf("  wrapper directory %d files", w.directory);
        for (NSString *n in [w.fileWrappers.allKeys sortedArrayUsingSelector:@selector(compare:)]) printf(" '%s' %lu", n.UTF8String, w.fileWrappers[n].regularFileContents.length);
        printf("\n");
        Print(w.fileWrappers[@"TXT.rtf"].regularFileContents);
        Runs([[NSAttributedString alloc] initWithRTFDFileWrapper:w documentAttributes:NULL]);
        NSData *d = [s RTFDFromRange:all documentAttributes:@{}];
        printf("  flat %lu magic %.4s\n", d.length, (const char *)d.bytes);
        Runs([[NSAttributedString alloc] initWithRTFD:d documentAttributes:NULL]);
        NSError *error = nil;
        NSFileWrapper *w2 = [s fileWrapperFromRange:all documentAttributes:@{NSDocumentTypeDocumentAttribute: NSRTFDTextDocumentType} error:&error];
        printf("  by type: %d %lu\n", w2.directory, w2.fileWrappers.count);
        NSData *d2 = [s dataFromRange:all documentAttributes:@{NSDocumentTypeDocumentAttribute: NSRTFDTextDocumentType} error:&error];
        printf("  data by type: %.4s\n", (const char *)d2.bytes);
        NSAttributedString *again = [[NSAttributedString alloc] initWithData:d2 options:@{} documentAttributes:NULL error:&error];
        printf("  sniffed %lu\n", again.length);
    }
    {
        printf("== non-contiguous\n");
        NSMutableString *long_ = [NSMutableString string];
        for (int i = 0; i < 400; i++) [long_ appendFormat:@"line number %d of a long document\n", i];
        NSTextStorage *ts = [[NSTextStorage alloc] initWithString:long_ attributes:plain];
        NSLayoutManager *lm = [NSLayoutManager new];
        printf("  default allows %d has %d\n", lm.allowsNonContiguousLayout, lm.hasNonContiguousLayout);
        lm.allowsNonContiguousLayout = YES;
        NSTextContainer *tc = [[NSTextContainer alloc] initWithSize:NSMakeSize(300, 1e7)];
        [lm addTextContainer:tc];
        [ts addLayoutManager:lm];
        printf("  allows %d has %d unlaid %lu\n", lm.allowsNonContiguousLayout, lm.hasNonContiguousLayout, lm.firstUnlaidCharacterIndex);
        [lm ensureLayoutForCharacterRange:NSMakeRange(8000, 40)];
        printf("  after ensure: has %d first unlaid char %lu glyph %lu\n", lm.hasNonContiguousLayout, lm.firstUnlaidCharacterIndex, lm.firstUnlaidGlyphIndex);
        NSRange g = [lm glyphRangeForCharacterRange:NSMakeRange(8000, 10) actualCharacterRange:NULL];
        printf("  glyphs %lu,%lu height %g\n", g.location, g.length, [lm lineFragmentRectForGlyphAtIndex:g.location effectiveRange:NULL].size.height);
        [lm ensureLayoutForTextContainer:tc];
        printf("  all: used %s unlaid %lu frag %s\n", R([lm usedRectForTextContainer:tc]), lm.firstUnlaidCharacterIndex, R([lm lineFragmentRectForGlyphAtIndex:g.location effectiveRange:NULL]));
    }
} return 0; }
