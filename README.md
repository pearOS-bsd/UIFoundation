# UIFoundation

UIFoundation: the text system under AppKit.  Today taken from the Mac's cache; the biggest missing piece for an AppKit of our own.

**Status: started** — `src/NSTextStorage.{h,m}` (NSTextStorage, NSConcreteTextStorage) is written from Apple's observed behaviour and compared against Apple's class in CI (`test/textstorage_probe.m`, `.github/workflows/textstorage.yml`, empty diff on macOS 26).  Everything else (NSLayoutManager, NSTextContainer, NSFont, ...) is still taken from the Mac's cache.  See `docs/development/APPKIT-SAME-AS-APPLE.md` in https://github.com/pearOS-bsd/docs.  It is one piece of a cache of our own for pearOS (see `docs/development/CACHE-LIBRARIES.md` in https://github.com/pearOS-bsd/docs).

Source: our own.
