# Unlocks the newest results: bash open.sh <key.pem> <folder> [night-b]
mkdir -p "$2"; lock="$(cd "$(dirname "$0")" && pwd)/lock.pem"; t=$(mktemp -d)
one() {
  git clone -q --depth 1 -b $4-results-$1 https://github.com/sasha720709/Squared-Notebook "$t/$1" 2>/dev/null || { echo "$1: no results"; return; }
  cat "$t/$1"/results.* | openssl smime -decrypt -binary -inform DER -inkey "$2" -recip "$lock" -out "$t/$1.tgz" && mkdir -p "$3/$1" && tar xzf "$t/$1.tgz" -C "$3/$1" --strip-components=1 && echo "$1: $(git -C "$t/$1" log -1 --format=%cd), $(ls "$3/$1" | tr '\n' ' ')"
}
for part in inside use random more; do one $part "$1" "$2" "${3:-night}" & done; wait
