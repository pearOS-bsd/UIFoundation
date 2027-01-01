/* Lines of an attributed string in a width: what string drawing and the layout manager share.  BSD-2-Clause. */
#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import "NSStringDrawing.h"

/* option of UIFLayoutString only: a line is kept when its top is inside the height */
enum { UIFPartialLines = 1 << 30,
    UIFLayoutManagerLines = 1 << 29 };   /* the rules of NSLayoutManager: lines end at the right edge and keep their trailing space */

typedef struct {
    CTLineRef line;             /* what is drawn (may be truncated or justified) */
    NSRange range;              /* characters of the string, with the paragraph separator */
    CGFloat x, top;             /* of the line in the text block */
    CGFloat width;              /* used width: the trailing white space counts, up to the right edge */
    CGFloat ascent, height;     /* baseline is top + ascent */
    CGFloat leading;            /* added below the line with NSStringDrawingUsesFontLeading */
    CGFloat before, lineSpacing, after;     /* paragraph spacing above; line and paragraph spacing below, when a line follows */
    CGFloat fragmentX, fragmentWidth;       /* of the part of the row a flowing line is in */
} UIFLine;

/* lines that flow round what a text container excludes: propose takes a line rectangle (top from the start of the text, x from the container)
 * and answers the part of it there is room in, and what remains of the row; an empty answer ends the text */
typedef struct { CGRect (^__unsafe_unretained propose)(CGRect rect, CGRect *remaining); CGFloat width, padding; } UIFFlow;

typedef struct { UIFLine *lines; NSUInteger count; CGFloat minX, maxX, height; } UIFLayout;

UIFLayout UIFLayoutFlow(NSAttributedString *string, const UIFFlow *flow, NSStringDrawingOptions options);
/* width and height <= 0: no limit.  Free the result with UIFLayoutFree. */
UIFLayout UIFLayoutString(NSAttributedString *string, CGFloat width, CGFloat height, NSStringDrawingOptions options, NSUInteger maximumLines);
void UIFLayoutFree(UIFLayout *layout);
/* one line at its baseline, in the current graphics context: the backgrounds, or the glyphs with their underlines */
void UIFDrawLine(CGContextRef c, CTLineRef line, CGPoint baseline, BOOL flipped, BOOL background, CGFloat below, CGFloat height);
/* the line height and baseline of a font, as -[NSLayoutManager defaultLineHeightForFont:] computes them */
void UIFFontLineMetrics(CTFontRef font, BOOL usesFontLeading, CGFloat *ascent, CGFloat *descent, CGFloat *leading);
