#!/bin/bash
# bash tools/sky/sky.sh <worktree of the app> [seconds]: the checks "icloud" and "drive" without a Mac, in a container with Swift (Docker).
# Pretend devices share a pretend iCloud; the app's own code does all the rest. About two minutes, results in $W/out_*.txt.
# Right is: "0 things wrong" everywhere except "with the old rules" and "as it was before", and "0 questions on the main thread".
# Once it is built, "AGAIN=1" runs it again without building.
B=$(cd "$(dirname "$0")/../.." && pwd); R=$(cd "$1" && pwd); S=${2:-45}; W=${W:-/tmp/sky-check}; I=swift:latest
if [ -z "$AGAIN" ]; then
  rm -rf "$W/apple" "$W/app" "$W/obj" "$W/m" && mkdir -p "$W/obj" "$W/m" "$W/cz" && cp -r "$B/tools/types/stand-ins" "$W/apple" || exit 1
  # Ink that is really kept, files that are really read, and no window.
  (cd "$W/apple" && patch -s -p1 < "$B/tools/sky/real.patch") || { echo "the stand-ins have changed: real.patch doesn't fit"; exit 1; }
  printf 'module CZ [system] { header "z.h"\n link "z" }\n' > "$W/cz/module.modulemap"; printf '#include <zlib.h>\n' > "$W/cz/z.h"
  python3 "$B/tools/types/prepare.py" "$R/SquaredNotebook" "$W/app" > /dev/null && cp -r "$B/try" "$W/try" && (cd "$W" && python3 try/saving.py && python3 "$B/tools/sky/fit.py" "$W" "$B") || exit 1
  cp "$B/tools/sky/program.swift" "$W/m/main.swift"; cp "$R/SquaredNotebook/Guide.json" "$W/"
  docker run --rm --network none -v "$W:/w" -w /w $I sh -c "swiftc -swift-version 5 -enable-testing -suppress-warnings -Onone -j4 -emit-library -emit-module -module-name Apple -I cz -emit-module-path Apple.swiftmodule -o libApple.so apple/*.swift -lz && cd obj && swiftc -swift-version 5 -enable-bare-slash-regex -suppress-warnings -Onone -enable-testing -parse-as-library -enable-batch-mode -j4 -module-name SquaredNotebook -I /w -I /w/cz -emit-module -emit-module-path ../SquaredNotebook.swiftmodule -c ../app/*.swift && cd .. && swiftc -swift-version 5 -Onone -I . -I cz -o sky m/main.swift obj/*.o -L . -lApple -lz -Xlinker -rpath -Xlinker /w" > "$W/compile.txt" 2>&1 || { grep -E "error|undefined" "$W/compile.txt" | cut -c1-240 | sort -u | head -20; exit 1; }
fi
one() { O=$1; shift; docker run --rm --network none -v "$W:/w" -w /w $I sh -c "HOME=/tmp/h; export HOME; mkdir -p /tmp/h/documentsDirectory /tmp/h/applicationSupportDirectory; cp sky Guide.json /tmp/; timeout $((S+110)) /tmp/sky icloud $*; echo \"ended with \$?\"" > "$W/out_$O.txt" 2>&1; }
# Everything; storms where files come only when they are asked for; the same while the app is closed in the middle of it;
# and everything with Google Drive, which shares the rules.
one all quick & one lazy quick lazy many for=$S $((RANDOM)) & one cut quick lazy cut many for=$S $((RANDOM)) & one drive drive quick & wait
for o in all lazy cut drive; do echo "== $o"; grep "WRONG\|wrong\|iCloud was\|ended\|Fatal\|crashed" "$W/out_$o.txt" | cut -c1-230 | head -30; done
