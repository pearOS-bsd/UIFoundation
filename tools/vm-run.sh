#!/bin/sh
# Builds a probe of test/ with our sources for pearOS (clang for x86_64-apple-macosx, ld64.lld, the header tree of dyld/tools/sdk, the stub frameworks of open/) and runs it under darwinator
# with the real Foundation of the cache, so the output can be diffed with the one of Apple's classes on macOS.  On the FreeBSD test VM, in a directory of your own:
#   sh tools/vm-run.sh test/textstorage_probe.m src/NSTextStorage.m          (needs /root/oss/sdk and an open build output in $OUT/fw, see open/build-appkit-bsd.sh)
W=${SDK_WORK:-/root/oss}; OUT=${OUT:-../out2}; P=${PEAR_REPOS:-/root/wf-appkit/P}
I=$W/sdk/usr/include; RES=$(ls -d /usr/local/llvm*/lib/clang/*/include 2>/dev/null | tail -1); LD=$(ls /usr/local/llvm*/bin/ld64.lld | tail -1); R=$W/sdk/ravyn; ST=$W/sdk/stubs
HERE=$(cd "$(dirname "$0")" && pwd)
T="--target=x86_64-apple-macosx14.0 -DXNU_PLATFORM_MacOSX -nostdinc -isystem $RES -isystem $I"
C="cc $EXTRA $T -x objective-c -fobjc-runtime=macosx-14.0 -fobjc-arc -isystem $R -isystem $ST -Wno-everything -include $P/open/bsd-decls.h -include $HERE/vm-compat.h"
OBJS=""; for f in "$@"; do o=$(basename $f .m).o; $C -c $f -o $o 2>&1 | grep error | head -8; OBJS="$OBJS $o"; done
$LD -arch x86_64 -platform_version macos 12.0 14.0 -undefined dynamic_lookup -F $OUT/fw -L $P/darwinator/tests/macho-toolchain -L $P/darwinator/tests/macho-toolchain/objc -lSystem -lobjc -framework Foundation -o probe-run $OBJS 2>&1 | grep -v warning | head -5
timeout 120 ./probe-run > run.txt 2> run.err; echo "exit $?"; wc -l run.txt; head -5 run.err | cut -c1-200
