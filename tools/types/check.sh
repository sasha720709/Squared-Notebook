#!/bin/bash
# The types of the app's Swift files without a Mac, in about a minute: wrong arguments, optionals, threads, missing names.
# bash tools/types/check.sh <folder SquaredNotebook, or app/ of the check program> [strict]
# It needs Docker and the image swift:latest (5.6 GB, two minutes the first time). Everything lands in /tmp/types.
HERE=$(cd "$(dirname "$0")" && pwd) W=/tmp/types SWIFT="docker run --rm --network none -v /tmp/types:/w -w /w swift:latest"
[ -d "${1:-}" ] || { sed -n 2,4p "$0"; exit 1; }
docker info > /dev/null 2>&1 || { echo "Start the service first, as a background task: exec dockerd > /tmp/dockerd.log 2>&1"; exit 1; }
docker image inspect swift:latest > /dev/null 2>&1 || docker pull -q swift:latest
mkdir -p $W/module && SUM=$(cat "$HERE"/stand-ins/*.swift | md5sum | cut -c1-12)
if [ ! -f $W/module/$SUM ]; then
  rm -rf $W/stand-ins && cp -r "$HERE/stand-ins" $W/
  $SWIFT sh -c "swiftc -swift-version 5 -enable-testing -suppress-warnings -diagnostic-style llvm -emit-module -module-name Apple -o module/Apple.swiftmodule stand-ins/*.swift" > $W/module.txt 2>&1 && touch $W/module/$SUM
  grep "error:" $W/module.txt | cut -c1-240 | head -20
fi
ONE=$(echo "$1" | md5sum | cut -c1-8)
python3 "$HERE/prepare.py" "$1" $W/$ONE > /dev/null || exit 1
[ "${2:-}" = strict ] && HOW="-strict-concurrency=complete" || HOW="-suppress-warnings"
$SWIFT sh -c "swiftc -typecheck -swift-version 5 $HOW -enable-bare-slash-regex -continue-building-after-errors -diagnostic-style llvm -j$(nproc) -module-name SquaredNotebook -I module $ONE/*.swift" > $W/$ONE.txt 2>&1
# All of Apple's names are one module here, so a missing line `import` has to be looked for. Only the checks: the app is compiled often enough.
ls "$1"/Try-*.swift > /dev/null 2>&1 && python3 "$HERE/imports.py" "$1"/Try-*.swift | grep needs
python3 "$HERE/report.py" $W/$ONE.txt $W/$ONE "$HERE/known.txt" ${2:-}
