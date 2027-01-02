# How well letters are found, and how long it takes: see samples.swift. Inside docked.sh.
here=$(cd "$(dirname "$0")" && pwd); W=${W:-/tmp/hand-samples}; mkdir -p $W
cat "$1"/SquaredNotebook/Hand.swift $here/samples.more > $W/Hand.swift && cp "$1"/SquaredNotebook/Letters.json $W/ && cp $here/samples.swift $W/main.swift
docker run --rm --network none --memory 2g -v $W:/w -w /w swift:latest sh -c "swiftc -swift-version 5 -O -o t Hand.swift main.swift 2>&1 | grep error; timeout 500 ./t ${2:-all} ${3:-} ${4:-}"
