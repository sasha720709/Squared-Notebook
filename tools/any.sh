# Waits until one of these runs is done. $1: seconds at most, the rest: ids.
R=repos/sasha720709/Squared-Notebook/actions/runs; END=$((SECONDS+$1)); shift
while [ $SECONDS -lt $END ]; do
  for r in "$@"; do L=$(gh api $R/$r --jq '"\(.status) \(.conclusion) \(.head_branch)"' 2>/dev/null); case "$L" in completed*) echo "$r $L"; date; exit 0;; esac; done
  sleep 10
done
for r in "$@"; do echo "$r $(gh api $R/$r --jq '"\(.status) \(.conclusion) \(.head_branch)"')"; done; date
