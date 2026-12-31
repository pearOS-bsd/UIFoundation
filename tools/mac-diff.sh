#!/bin/sh
# On a Mac: builds src/ into libUIFoundation.dylib and runs the differential tests against Apple's UIFoundation.  usage: sh tools/mac-diff.sh [test...]
cd "$(dirname "$0")/.." && mkdir -p out || exit 1
UIF=/System/Library/PrivateFrameworks/UIFoundation.framework/UIFoundation
fail=0
clang -fobjc-arc -dynamiclib -Wno-nullability-completeness -o out/libUIFoundation.dylib src/*.m -framework Foundation -framework CoreFoundation -framework CoreGraphics -framework CoreText -install_name "$PWD/out/libUIFoundation.dylib" || exit 1
for t in ${@:-constants}; do
	case $t in
	constants)
		clang -fobjc-arc -framework Foundation -o out/constprobe test/constprobe.m || exit 1
		out/constprobe $UIF test/constants.txt >out/$t.apple
		out/constprobe "$PWD/out/libUIFoundation.dylib" test/constants.txt >out/$t.ours ;;
	esac
	if diff -u out/$t.apple out/$t.ours >out/$t.diff; then echo "$t: same ($(wc -l <out/$t.apple) lines)"; else echo "$t: DIFF"; head -40 out/$t.diff; fail=1; fi
done
exit $fail
