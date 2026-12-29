# Packs the results so that only the owner of the key can read them, and puts them on a branch of their own.
N=/tmp/night; kit="$(cd "$(dirname "$0")" && pwd)"
[ -d $N/out ] || exit 0
cp /tmp/run.log $N/notes.txt $N/trying.txt $N/trying.bin $N/out/ 2>/dev/null
cp $N/stub/calls.txt $N/stub/leaked.txt $N/out/ 2>/dev/null
mkdir -p $N/out/crashes; cp ~/Library/Logs/DiagnosticReports/SquaredNotebook* $N/out/crashes/ 2>/dev/null
cd $N && for f in shots/*.jpg; do sips -Z 1000 "$f" > /dev/null; done; mv shots pictures out/ 2>/dev/null
mkdir /tmp/send && cd /tmp/send
tar czf - -C $N out | openssl smime -encrypt -aes-256-cbc -binary -outform DER -stream "$kit/lock.pem" | split -b 90m - results.
git init -q -b $GITHUB_REF_NAME-results-$PART && git add -A && git -c user.name=night -c user.email=night@example.com commit -qm "Locked results"
git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY" $GITHUB_REF_NAME-results-$PART
