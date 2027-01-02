# Runs one command with Docker's service, and stops the service again if it was started here: bash docked.sh <command …>
mine=
if ! docker info > /dev/null 2>&1; then
  dockerd > /tmp/dockerd.log 2>&1 & mine=$!
  for n in $(seq 1 40); do docker info > /dev/null 2>&1 && break; sleep 0.5; done
fi
"$@"; code=$?
[ -n "$mine" ] && { kill "$mine"; wait "$mine" 2>/dev/null; }
exit $code
