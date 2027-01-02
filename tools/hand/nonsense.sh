# Somebody who doesn't write the sample of their handwriting, but taps, draws lines or scribbles: the learning has to come
# to an end, and nothing that isn't a number may come out. Without a Mac:
#   bash tools/docked.sh bash tools/hand/nonsense.sh <worktree of the app> [first seed] [seconds]
here=$(cd "$(dirname "$0")" && pwd); W=${W:-/tmp/hand-check}; mkdir -p $W
cp "$1/SquaredNotebook/Hand.swift" $W/Hand.swift && cp $here/nonsense.swift $W/main.swift
docker run --rm --network none --memory 2g -v $W:/w -w /w swift:latest sh -c "swiftc -swift-version 5 -O -o t Hand.swift main.swift 2>&1 | grep error; timeout $((${3:-30} + 40)) ./t ${2:-1} ${3:-30} > out.txt 2>&1; echo ended with \$?"
grep "NOT A NUMBER\|CAN'T" $W/out.txt | head -5; tail -1 $W/out.txt
