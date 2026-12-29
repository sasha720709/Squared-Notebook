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
xcodebuild build-for-testing -quiet -project SquaredNotebook.xcodeproj -scheme SquaredNotebook -destination "id=$pad" -derivedDataPath /tmp/dd ENABLE_USER_SCRIPT_SANDBOXING=NO > /tmp/build.log 2>&1 || { grep -E "error:" /tmp/build.log | sort -u | head -80 > $N/out/build-failed.txt; tail -40 /tmp/build.log >> $N/out/build-failed.txt; exit 1; }
one() { # name, device, what to run
  name=$1; on=$2; shift 2
  xcrun simctl boot $on 2>/dev/null; xcrun simctl bootstatus $on > /dev/null
  xcodebuild test-without-building -project SquaredNotebook.xcodeproj -scheme SquaredNotebook -destination "id=$on" -derivedDataPath /tmp/dd -resultBundlePath /tmp/$name.xcresult -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance 600 "$@" > /tmp/$name.log 2>&1
  xcrun xcresulttool get test-results summary --path /tmp/$name.xcresult > $N/out/$name.json 2>&1
  grep -E "^Test Case .*(passed|failed)|error: |Restarting after|TEST EXECUTE" /tmp/$name.log | sed -E "s#/Users/runner/work/[^ ]*/app/##" > $N/out/$name.txt
}
if [ -s ../kit/which.txt ]; then
  one some $pad $(sed 's/^/-only-testing:/' ../kit/which.txt)
else
  one inside $pad -only-testing:Inside
  one use $pad -only-testing:Hands/UseTests
  one monkey $pad -only-testing:Hands/MonkeyTests -skip-testing:Hands/MonkeyTests/testPhone
  one phone $phone -only-testing:Hands/MonkeyTests/testPhone
fi
