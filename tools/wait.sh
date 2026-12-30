cd /home/claude/squared-notebook; H=$(git rev-parse ${2:-origin/main}); R=repos/sasha720709/Squared-Notebook/actions
for i in $(seq 1 ${1:-14}); do L=$(gh api "$R/runs?head_sha=$H&branch=main&per_page=1" --jq '.workflow_runs[0]|"\(.id) \(.run_number) \(.status) \(.conclusion)"'); case "$L" in *completed*) break;; esac; [ $i -lt ${1:-14} ] && sleep 8; done
echo $L; set -- $L; [ "$3" = completed ] && gh api $R/jobs/$(gh api $R/runs/$1/jobs --jq '.jobs[0].id')/logs | grep -E "\.swift:[0-9]+:[0-9]+: error:|error: |Upload succeeded" | cut -c1-330 | sort -u | head -12; true
