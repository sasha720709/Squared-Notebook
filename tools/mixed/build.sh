#!/bin/bash
# bash tools/mixed/build.sh <new|old> <worktree>: one version of the app as a program that plays a device, in $W/<new|old>.
B=$(cd "$(dirname "$0")/../.." && pwd) K=$1 R=$(cd "$2" && pwd) P=${W:-/tmp/mixed}/$1
rm -rf "$P" && mkdir -p "$P/obj" "$P/m" "$P/cz"
printf 'module CZ [system] { header "z.h"\n link "z" }\n' > "$P/cz/module.modulemap"; printf '#include <zlib.h>\n' > "$P/cz/z.h"
python3 "$B/tools/types/prepare.py" "$R/SquaredNotebook" "$P/app" > /dev/null || exit 1
cp -r "$B/tools/types/stand-ins" "$P/apple" && (cd "$P/apple" && patch -s -p1 < "$B/tools/sky/real.patch") || { echo "the stand-ins have changed: real.patch doesn't fit"; exit 1; }
# 1.0 and 1.0.1 keep everything in ICloud.swift and have no Keeper.swift.
if [ -f "$R/SquaredNotebook/Keeper.swift" ]; then F=new; cp -r "$B/try" "$P/try" && (cd "$P" && python3 try/saving.py && python3 "$B/tools/sky/fit.py" "$P" "$B") || exit 1
else F=old; python3 "$B/tools/mixed/before/fit.py" "$P" || exit 1; fi
python3 "$B/tools/mixed/player.py" "$P" $F || exit 1
cp "$B/tools/sky/program.swift" "$P/m/main.swift"; cp "$R/SquaredNotebook/Guide.json" "$P/"
docker run --rm --network none -v "$P:/w" -w /w swift:latest sh -c "swiftc -swift-version 5 -enable-testing -suppress-warnings -Onone -j4 -emit-library -emit-module -module-name Apple -I cz -emit-module-path Apple.swiftmodule -o libApple.so apple/*.swift -lz && cd obj && swiftc -swift-version 5 -enable-bare-slash-regex -suppress-warnings -Onone -enable-testing -parse-as-library -enable-batch-mode -j4 -module-name SquaredNotebook -I /w -I /w/cz -emit-module -emit-module-path ../SquaredNotebook.swiftmodule -c ../app/*.swift && cd .. && swiftc -swift-version 5 -Onone -I . -I cz -o sky m/main.swift obj/*.o -L . -lApple -lz -Xlinker -rpath -Xlinker /w" > "$P/compile.txt" 2>&1 || { grep -E "error|undefined" "$P/compile.txt" | cut -c1-240 | sort -u | head -20; exit 1; }
echo "$K: $(git -C "$R" log -1 --format='%h %s' 2>/dev/null | cut -c1-90)"
