# Unlocks the newest results: bash open.sh <key.pem> <folder>
set -e; mkdir -p "$2"; t=$(mktemp -d)
git clone -q --depth 1 -b night-results https://github.com/sasha720709/Squared-Notebook "$t/r"
cat "$t"/r/results.* | openssl smime -decrypt -binary -inform DER -inkey "$1" -recip "$(dirname "$0")/lock.pem" -out "$t/all.tgz"
tar xzf "$t/all.tgz" -C "$2"; ls "$2/out"
