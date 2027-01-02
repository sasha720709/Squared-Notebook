R=repos/sasha720709/Squared-Notebook/actions
for i in $(seq ${1:-3}); do
 L=$(gh api "$R/runs?branch=notebook-compiles&per_page=1" --jq '.workflow_runs[0]|"\(.id) \(.status) \(.conclusion)"'); set -- $L
 [ "$2" = completed ] && break; sleep 14; done
echo "$L"; J=$(gh api $R/runs/$1/jobs --jq '.jobs[0].id'); [ "$2" = completed ] && gh api $R/jobs/$J/logs | grep -E "error:|WORDS |STORE |errors" | cut -c30-300 | sort -u | head -40
