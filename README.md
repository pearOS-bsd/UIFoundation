# UIFoundation

UIFoundation: the text system under AppKit.  Today taken from the Mac's cache; the biggest missing piece for an AppKit of our own.

**Status: started** — our own, written from Apple's observed behaviour and compared against Apple's classes in CI (macOS 26 runner, same probe program run against Apple's and ours, empty diff): `NSTextStorage` (+ `NSConcreteTextStorage`), `NSParagraphStyle`, `NSMutableParagraphStyle`, `NSTextTab`, `NSTextList`, `NSTextBlock`, `NSTextTable`, `NSTextTableBlock` (the layout and drawing methods of the block classes are still missing), `NSFont` and `NSFontDescriptor` (toll-free with CTFont and CTFontDescriptor; missing: the extra keys Apple archives for the title bar and fixed pitch user fonts, `NSFontCollection`, `NSFontManager` stays in AppKit), and the 273 exported constants.  Everything else (NSLayoutManager, NSTextContainer, NSFont, ...) is still taken from the Mac's cache.  What apps and the desktop use of UIFoundation is measured by `tools/demand.py` (see `docs/development/UIFOUNDATION.md`).  `tools/mac-diff.sh` builds `src/` on a Mac and compares it with Apple's; `tools/remote-diff.sh` does that on the Mac VM.  `tools/vm-run.sh` builds a probe for pearOS and runs it under darwinator.  See `docs/development/APPKIT-SAME-AS-APPLE.md` in https://github.com/pearOS-bsd/docs.

Source: our own.
