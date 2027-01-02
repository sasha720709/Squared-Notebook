# Runs one command with Docker's service: bash docked.sh <command …>
# Several may run at once. The last one stops the service again, if it was started here; that also holds when one of them is killed.
P=/tmp/docked.pid
exec 8> /tmp/docked.door 9> /tmp/docked.use
finish() {
  code=$?; trap - EXIT TERM INT
  flock 8; flock -u 9
  if [ -s $P ] && flock -n 9; then
    kill "$(cat $P)" 2> /dev/null; for n in $(seq 1 60); do kill -0 "$(cat $P)" 2> /dev/null || break; sleep 0.25; done; rm -f $P
  fi
  exit $code
}
trap finish EXIT; trap 'exit 143' TERM INT
# One at a time starts or stops it.
flock 8; flock -s 9
if ! docker info > /dev/null 2>&1; then
  # In a group of its own: a time limit for the command isn't one for the service.
  setsid dockerd > /tmp/dockerd.log 2>&1 8>&- 9>&- & echo $! > $P
  for n in $(seq 1 60); do docker info > /dev/null 2>&1 && break; sleep 0.5; done
fi
flock -u 8
"$@" 8>&- 9>&-
