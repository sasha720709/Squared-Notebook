# Learns samples that look like real writing, without a Mac, with the code of one or two worktrees. Two: has a change altered
# what is learned? It says "same" or "different" for every sample.
#   bash tools/docked.sh bash tools/hand/samples.sh en,ru,he <worktree> [<other worktree>]
here=$(cd "$(dirname "$0")" && pwd); W=${W:-/tmp/hand-check}; only=$1; shift; n=0
for app in "$@"; do
  n=$((n + 1)); mkdir -p $W/$n; cp "$app/SquaredNotebook/Hand.swift" $W/$n/Hand.swift
  python3 - "$app/SquaredNotebook/OwnHand.swift" $here/samples.swift $W/$n/main.swift <<'P'
import sys
t = open(sys.argv[1]).read(); a = t.index('    private static let latin = '); b = t.index('\n    ]\n', a) + len('\n    ]\n')
open(sys.argv[3], 'w').write(open(sys.argv[2]).read().replace('//SAMPLES\n', t[a:b]))
P
done
docker run --rm --network none --memory 3g -v $W:/w swift:latest sh -c "for k in \$(seq $n); do (cd /w/\$k && swiftc -swift-version 5 -O -o t Hand.swift main.swift 2>&1 | grep error:; timeout 100 ./t $only > out.txt 2>&1) & done; wait"
if [ $n = 1 ]; then cat $W/1/out.txt; else paste -d'|' $W/1/out.txt $W/2/out.txt | awk -F'|' '{x = $1; y = $2; sub(/.* /, "", x); sub(/.* /, "", y); print (x == y ? "same      " : "different ") $1}'; fi
