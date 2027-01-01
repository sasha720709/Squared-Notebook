# Waits for both Macs of the newest commit of /tmp/symbols, and puts what they say into /tmp/ink_1.log and /tmp/ink_2.log. $1: seconds at most.
R=repos/sasha720709/Squared-Notebook/actions; rm -f /tmp/ink_1.log /tmp/ink_2.log; H=${2:-$(git -C /tmp/symbols rev-parse HEAD)}; END=$((SECONDS+${1:-200}))
while :; do
  I=$(gh api "$R/runs?head_sha=$H&per_page=1" --jq '.workflow_runs[0].id' 2>/dev/null)
  J=$(gh api "$R/runs/$I/jobs" --jq '.jobs[]|"\(.id) \(.name) \(.status) \(.conclusion) \(.started_at)"' 2>/dev/null)
  [ -n "$J" ] && ! echo "$J" | grep -qv completed && break
  [ $SECONDS -lt $END ] || break
  sleep 8
done
echo "$I"; echo "$J"
echo "$J" | while read id name line state rest; do
  case "$line $state" in *completed*) n=$(echo "$name $line" | tr -dc 0-9); gh api $R/jobs/$id/logs 2>/dev/null | grep -aE "Z [WLOS] |P:" | grep -v "36;1m" | cut -c30- > /tmp/ink_$n.log; echo "$n: $(wc -l < /tmp/ink_$n.log) lines";; esac
done; date
