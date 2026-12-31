/* Lines of an attributed string in a width: what string drawing and the layout manager share.  BSD-2-Clause. */
#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import "NSStringDrawing.h"

/* option of UIFLayoutString only: a line is kept when its top is inside the height */
enum { UIFPartialLines = 1 << 30 };

typedef struct {
    CTLineRef line;             /* what is drawn (may be truncated or justified) */
    NSRange range;              /* characters of the string, with the paragraph separator */
    CGFloat x, top;             /* of the line in the text block */
    CGFloat width;              /* used width: the trailing white space counts, up to the right edge */
    CGFloat ascent, height;     /* baseline is top + ascent */
    CGFloat leading;            /* added below the line with NSStringDrawingUsesFontLeading */
} UIFLine;

typedef struct { UIFLine *lines; NSUInteger count; CGFloat minX, maxX, height; } UIFLayout;

/* width and height <= 0: no limit.  Free the result with UIFLayoutFree. */
UIFLayout UIFLayoutString(NSAttributedString *string, CGFloat width, CGFloat height, NSStringDrawingOptions options, NSUInteger maximumLines);
void UIFLayoutFree(UIFLayout *layout);
/* the line height and baseline of a font, as -[NSLayoutManager defaultLineHeightForFont:] computes them */
void UIFFontLineMetrics(CTFontRef font, BOOL usesFontLeading, CGFloat *ascent, CGFloat *descent, CGFloat *leading);
