#!/bin/sh
# On a Mac: builds src/ into libUIFoundation.dylib and runs the differential tests against Apple's UIFoundation.  usage: sh tools/mac-diff.sh [test...]
cd "$(dirname "$0")/.." && mkdir -p out || exit 1
UIF=/System/Library/PrivateFrameworks/UIFoundation.framework/UIFoundation
fail=0
objs=
for s in src/*.m; do
	o=out/$(basename $s .m).o; arc=-fobjc-arc
	grep -q 'compile without ARC\|compiled without ARC' $s && arc=-fno-objc-arc
	clang $arc -Wno-nullability-completeness -c -o $o $s || exit 1; objs="$objs $o"
done
clang -dynamiclib -o out/libUIFoundation.dylib $objs -framework Foundation -framework CoreFoundation -framework CoreGraphics -framework CoreText -install_name "$PWD/out/libUIFoundation.dylib" || exit 1
for t in ${@:-constants font stringdraw layout rich textkit2 rtfd table exclusion}; do
	case $t in
	constants)
		clang -fobjc-arc -framework Foundation -o out/constprobe test/constprobe.m || exit 1
		out/constprobe $UIF test/constants.txt >out/$t.apple
		out/constprobe "$PWD/out/libUIFoundation.dylib" test/constants.txt >out/$t.ours ;;
	*)	# one source, linked with AppKit (Apple's) and with ours alone
		clang -fobjc-arc -Wno-deprecated-declarations -o out/$t.apple.bin test/${t}_probe.m -framework AppKit -framework Foundation -framework CoreText -framework CoreGraphics || exit 1
		clang -fobjc-arc -DOURS -Wno-deprecated-declarations -o out/$t.ours.bin test/${t}_probe.m out/libUIFoundation.dylib -framework Foundation -framework CoreText -framework CoreGraphics || exit 1
		out/$t.apple.bin >out/$t.apple 2>out/$t.apple.err || echo "$t: apple exit $?"
		out/$t.ours.bin >out/$t.ours 2>out/$t.ours.err || { echo "$t: ours exit $?"; head -5 out/$t.ours.err | cut -c1-200; } ;;
	esac
	if diff -u out/$t.apple out/$t.ours >out/$t.diff; then echo "$t: same ($(wc -l <out/$t.apple) lines)"; else echo "$t: DIFF"; head -40 out/$t.diff; fail=1; fi
done
exit $fail
