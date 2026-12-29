# Builds the copy of the app and runs all tests, or those in which.txt (one name for -only-testing on each line).
cd "$(dirname "$0")/.."
N=/tmp/night; mkdir -p $N/stub $N/out $N/shots; cp kit/seed.txt $N/; cp -R kit/files $N/files
(cd app && git rev-parse HEAD) > $N/out/version.txt; cp kit/seed.txt $N/out/
python3 kit/static.py app > $N/out/static.txt 2>&1
python3 kit/prepare.py app kit > $N/out/prepare.txt 2>&1
(cd $N && exec python3 "$OLDPWD/kit/stub.py" > $N/out/stub.txt 2>&1) &
cd app
find_one() { xcrun simctl list devices available | grep "$1" | tail -1 | grep -oE '[0-9A-F-]{36}'; }
pad=$(find_one "iPad Air 11"); phone=$(find_one "iPhone")
xcodebuild build-for-testing -quiet -project SquaredNotebook.xcodeproj -scheme SquaredNotebook -destination "id=$pad" -derivedDataPath /tmp/dd ENABLE_USER_SCRIPT_SANDBOXING=NO -IDEBuildingContinueBuildingAfterErrors=YES > /tmp/build.log 2>&1 || { grep -E "error:" /tmp/build.log | sort -u | head -80 > $N/out/build-failed.txt; tail -5 /tmp/build.log >> $N/out/build-failed.txt; exit 1; }
one() { # name, device, what to run
  name=$1; on=$2; shift 2
  xcrun simctl boot $on 2>/dev/null; xcrun simctl bootstatus $on > /dev/null
  xcodebuild test-without-building -project SquaredNotebook.xcodeproj -scheme SquaredNotebook -destination "id=$on" -derivedDataPath /tmp/dd -resultBundlePath /tmp/$name.xcresult -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance 600 "$@" > /tmp/$name.log 2>&1
  xcrun xcresulttool get test-results summary --path /tmp/$name.xcresult > $N/out/$name.json 2>&1
  grep -E "^Test Case .*(passed|failed)|error: |Restarting after|TEST EXECUTE" /tmp/$name.log | sed -E "s#/Users/runner/work/[^ ]*/app/##" > $N/out/$name.txt
  tail -c 3000000 /tmp/$name.log | gzip > $N/out/$name.log.gz
}
M=-only-testing:Hands/MonkeyTests
if [ -s ../kit/which.txt ]; then
  # Tests chosen in which.txt are dealt out to the four machines.
  case $PART in inside) n=0 ;; use) n=1 ;; random) n=2 ;; more) n=3 ;; esac
  mine=$(awk -v n=$n 'NF && (NR - 1) % 4 == n { print "-only-testing:" $1 }' ../kit/which.txt)
  on=$pad; case "$mine" in
    *testPhone*) on=$phone ;;
    # Pictures for the App Store: the largest iPad, at 9:41 with a full battery.
    *Hands/Pictures*) on=$(find_one "iPad Pro 13"); xcrun simctl boot $on 2>/dev/null; xcrun simctl bootstatus $on > /dev/null
      xcrun simctl status_bar $on override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 ;;
  esac
  [ -z "$mine" ] || one $PART $on $mine
else
  case $PART in
    inside) one inside $pad -only-testing:Inside ;;
    use) one use $pad -only-testing:Hands/UseTests ;;
    random) one random $pad $M/testHome $M/testNotebook $M/testWhiteboard ;;
    more) one more $pad $M/testWithSlides $M/testWithBadAnswers; one phone $phone $M/testPhone ;;
  esac
fi
