# Builds the copy of the app and runs all tests, or those in which.txt (one name for -only-testing on each line).
cd "$(dirname "$0")/.."
N=/tmp/night; mkdir -p $N/stub $N/out $N/shots; cp kit/seed.txt $N/; cp -R kit/files $N/files
python3 kit/heavy.py $N/files
cp app/SquaredNotebook/Localizable.xcstrings $N/files/ 2>/dev/null
(cd app && git rev-parse HEAD) > $N/out/version.txt; cp kit/seed.txt $N/out/
python3 kit/static.py app > $N/out/static.txt 2>&1
# Whether both places still have the model for the iPad, and give single pieces of it.
[ "$PART" = random ] && for m in mlx-community/Qwen3.5-2B-MLX-4bit mlx-community/Qwen3.5-0.8B-MLX-4bit; do
  for from in "https://huggingface.co/$m/resolve/main/config.json" "https://www.modelscope.cn/api/v1/models/$m/repo/files?Revision=master&Recursive=false" "https://www.modelscope.cn/api/v1/models/$m/repo?Revision=master&FilePath=config.json" "https://www.modelscope.cn/api/v1/models/$m/repo?Revision=master&FilePath=model.safetensors"; do
    echo "== $from"; curl -sSL -m 60 -r 0-1999 -D - "$from" 2>&1 | head -c 4000 | strings | grep -iE "^HTTP|^content-(range|length)|safetensors|Sha256|curl:" | cut -c1-600
  done
done > $N/out/model.txt
# Tests chosen in which.txt are dealt out to the four machines.
case $PART in inside) n=0 ;; use) n=1 ;; random) n=2 ;; more) n=3 ;; esac
mine=$([ -s kit/which.txt ] && awk -v n=$n 'NF && (NR - 1) % 4 == n { print "-only-testing:" $1 }' kit/which.txt)
# Pictures for the App Store show its version: no Drive, and the app's own sign for every AI (as in ci_scripts/ci_post_clone.sh of the app).
[ -s kit/which.txt ] && [ -z "$mine" ] && exit 0
store=; case "$mine" in *Hands/Pictures*) store=store; rm -r app/SquaredNotebook/Assets.xcassets/{Mark,Gemini,Qwen}.imageset ;; esac
[ -n "$store" ] || rm kit/Hands/Pictures.swift
# Tests that aren't asked for can't stop the others from being built: they may be about a newer app.
case "$mine" in ''|*:Inside*) ;; *) rm kit/Inside/*.swift; echo 'import XCTest' > kit/Inside/None.swift ;; esac
case "$mine" in ''|*Hands/NewTests*) ;; *) rm -f kit/Hands/NewTests.swift ;; esac
python3 kit/prepare.py app kit $store $(grep -qE "ReadBelow|NewCircle" kit/which.txt 2>/dev/null && echo -taps) > $N/out/prepare.txt 2>&1
(cd $N && exec python3 "$OLDPWD/kit/stub.py" > $N/out/stub.txt 2>&1) &
[ -f kit/edition.txt ] && touch $N/edition
cd app
find_one() { xcrun simctl list devices available | grep "$1" | tail -1 | grep -oE '[0-9A-F-]{36}'; }
pad=$(find_one "iPad Air 11"); phone=$(find_one "iPhone")
# An older system for this part (old.txt: "random 18.6"): the smallest and oldest iPad and iPhone that have it.
old=$(awk -v p=$PART '$1 == p { print $2 }' ../kit/old.txt 2>/dev/null)
if [ -n "$old" ]; then
  runtime() { xcrun simctl list runtimes available | grep "iOS $old" | tail -1 | grep -oE 'com\.apple\.[A-Za-z0-9.-]+' | tail -1; }
  xcrun simctl list runtimes > $N/out/runtimes.txt 2>&1
  [ -n "$(runtime)" ] || xcodebuild -downloadPlatform iOS -buildVersion $old > /tmp/platform.log 2>&1; tail -c 2000 /tmp/platform.log >> $N/out/runtimes.txt 2>/dev/null
  xcrun simctl list runtimes >> $N/out/runtimes.txt 2>&1
  made() { for kind in "$@"; do xcrun simctl create Old "$kind" "$(runtime)" 2>> $N/out/runtimes.txt && return; done; }
  pad=$(made "iPad (7th generation)" "iPad (8th generation)" "iPad (9th generation)" "iPad (10th generation)"); phone=$(made "iPhone SE (2nd generation)" "iPhone SE (3rd generation)" "iPhone 16")
  xcrun simctl list devices | grep -E "$pad|$phone" > $N/out/device.txt; [ -n "$pad" ] || exit 1
fi
what="-project SquaredNotebook.xcodeproj -scheme SquaredNotebook -derivedDataPath /tmp/dd"
# For the newest system (newest.yml) one Mac builds and another one runs what was built.
if [ "$STEP" = run ]; then
  mkdir -p /tmp/dd/Build && tar xzf /tmp/built/built.tgz -C /tmp/dd/Build; what="-xctestrun $(ls /tmp/dd/Build/Products/*.xctestrun | head -1)"
  { sw_vers; xcodebuild -version; echo "$what"; xcrun simctl list devices available; } > $N/out/device.txt 2>&1
else
xcodebuild build-for-testing -quiet -project SquaredNotebook.xcodeproj -scheme SquaredNotebook -destination "id=$pad" -derivedDataPath /tmp/dd ENABLE_USER_SCRIPT_SANDBOXING=NO -IDEBuildingContinueBuildingAfterErrors=YES > /tmp/build.log 2>&1 || { grep -E "error:" /tmp/build.log | sort -u | head -80 > $N/out/build-failed.txt; tail -5 /tmp/build.log >> $N/out/build-failed.txt; exit 1; }
fi
[ "$STEP" = build ] && { tar czf /tmp/built.tgz -C /tmp/dd/Build Products; exit 0; }
one() { # name, device, what to run
  name=$1; on=$2; shift 2
  xcrun simctl boot $on 2>/dev/null; xcrun simctl bootstatus $on > /dev/null
  for try in 1 2 3; do  # A busy Mac sometimes says that it has no such device.
    rm -rf /tmp/$name.xcresult
    xcodebuild test-without-building $what -destination "id=$on" -resultBundlePath /tmp/$name.xcresult -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance 600 "$@" > /tmp/$name.log 2>&1
    grep -q "Unable to find a device" /tmp/$name.log || break; sleep 20; xcrun simctl bootstatus $on -b > /dev/null
  done
  xcrun xcresulttool get test-results summary --path /tmp/$name.xcresult > $N/out/$name.json 2>&1
  grep -E "^Test Case .*(passed|failed)|error: |Restarting after|TEST EXECUTE" /tmp/$name.log | sed -E "s#/Users/runner/work/[^ ]*/app/##" > $N/out/$name.txt
  tail -c 3000000 /tmp/$name.log | gzip > $N/out/$name.log.gz
  # What the Mac itself says about its graphics.
  if grep -qE "Timed out while requesting screenshot|a picture took" /tmp/$name.log; then
    log show --last 12m --style compact --predicate 'process == "kernel" OR process == "SimMetalHost" OR process == "SimRenderServer" OR process == "backboardd"' 2>/dev/null | grep -iE "gpu|hang|hung|stall|restart|reset|metal|paravirt|timed out|watchdog" | grep -v "ParavirtMapper\|ParavirtIOSurface" | tail -1500 | cut -c1-500 > $N/out/$name-graphics.txt
  fi
}
# And while a question to it (the file "asking", made by a test) has no answer yet.
(while sleep 1; do [ -f $N/asking ] && [ $(($(date +%s) - $(stat -f %m $N/asking))) -ge 3 ] && [ $(ls $N/out/asked-* 2>/dev/null | wc -l) -lt 12 ] || continue
  at=$(date +%H%M%S); for one in SquaredNotebook SpringBoard backboardd; do p=$(pgrep -x $one | tail -1); [ -z "$p" ] || { ps -o pcpu= -p $p > $N/out/asked-$at-$one.cpu; sample $p 2 -file $N/out/asked-$at-$one.txt; }; done; uptime >> $N/out/asked-load.txt
done) > /dev/null 2>&1 &
# While the app says itself that it stands still (the last line of its steps, once for each).
(while sleep 1; do last=$(tail -1 $N/out/steps.txt 2>/dev/null); case "$last" in *"stands still") ;; *) continue ;; esac
  [ "$last" != "$seen" ] && [ $(ls $N/out/still-* 2>/dev/null | wc -l) -lt 15 ] || continue
  seen=$last; p=$(pgrep -x SquaredNotebook | tail -1); [ -z "$p" ] || { at=$(date +%H%M%S); ps -o state=,pcpu= -p $p > $N/out/still-$at.cpu; sample $p 1 -file $N/out/still-$at.txt; }
done) > /dev/null 2>&1 &
# Once a second: a gap means that the whole Mac stood still, and not only the app.
(last=$(date +%s); while sleep 1; do now=$(date +%s); [ $((now - last)) -le 3 ] || echo "$(date -u +%H:%M:%S) after a gap of $((now - last)) s, load $(sysctl -n vm.loadavg)" >> $N/out/gaps.txt; last=$now; done) > /dev/null 2>&1 &
# Once a second: memory (KB) and processor of those that draw, and what the Mac has left.
(while sleep 1; do echo "$(date -u +%H:%M:%S) $(ps -Ao rss=,pcpu=,comm= | awk '{ n = split($3, p, "/"); w = p[n] } w ~ /^(SquaredNotebook|backboardd|SpringBoard|WindowServer|SimRenderServer|SimMetalHost|simdiskimaged)$/ || $2 > 60 { printf "%s %d %s%% | ", w, $1, $2 }') $(vm_stat | awk '/free|occupied by compressor|Swapouts/ { gsub(/\\./, ""); printf "%s ", $NF }') $(sysctl -n vm.swapusage | cut -c1-60)"; done > $N/out/each-second.txt) 2>/dev/null &
# Tests on several iPhones, one after the other: a line in phones.txt for each, "random iPhone 16".
phones() {
  awk -v p=$PART '$1 == p { $1 = ""; print substr($0, 2) }' ../kit/phones.txt | while read -r kind; do
    at=$(echo "$kind" | tr -dc 'A-Za-z0-9')
    if [ -n "$old" ]; then on=$(made "$kind"); else on=$(find_one "$kind ("); fi
    # Not every kind is there from the start.
    [ -n "$on" ] || on=$(xcrun simctl create "$kind" "$kind" "$(xcrun simctl list runtimes available | grep "^iOS" | tail -1 | grep -oE 'com\.apple\.[A-Za-z0-9.-]+' | tail -1)" 2>> $N/out/device.txt)
    [ -n "$on" ] || { echo "no $kind" >> $N/out/device.txt; continue; }
    echo "== $kind" >> $N/notes.txt; one phone-$at $on "$@" < /dev/null; xcrun simctl shutdown $on
    mkdir -p $N/done; for f in $N/shots/*.jpg; do mv "$f" "$N/done/$at-$(basename "$f")"; done
  done
  mv $N/done/*.jpg $N/shots/
}
# Where the app is, whenever it has used a whole processor for some time.
(while sleep 20; do set -- $(ps -Ao pid,pcpu,comm | grep 'SquaredNotebook.app/SquaredNotebook$' | sort -k2 -n | tail -1); [ -n "$1" ] || continue
  if [ "${2%%.*}" -ge 80 ]; then busy=$((busy + 1)); else busy=0; fi
  [ $busy -ge 2 ] && [ $(ls $N/out/busy-* 2>/dev/null | wc -l) -lt 8 ] && { sample $1 3 -file $N/out/busy-$(date +%H%M%S).txt; busy=0; }
done) > /dev/null 2>&1 &
M=-only-testing:Hands/MonkeyTests; U=-only-testing:Hands/UseTests
# Shares of the tests that use the app like a person: `0 3` are those whose number ends with 0 or 3. The two parts with the random tapping have less room. Not those that need an older app, a phone, a window of their own, or only measure something.
# A line in skip.txt leaves out those that run somewhere else in the same night.
skip=$(cat ../kit/skip.txt 2>/dev/null)
hands() { for f in UseTests NewTests; do grep -oE 'func test[A-Za-z]+' ../kit/Hands/$f.swift | sed "s#func #-only-testing:Hands/$f/#"; done | grep -vE '/test(Probe|Make(Library|Drive)|LeavingDrive|LibraryOfBefore|Pinched|Phone|Window|TabsHome)' | grep -vE "${skip:-nothing-is-skipped}" | awk -v s=" $* " 'index(s, " " NR % 10 " ")'; }
# An older app (before.txt) makes a library first, and the one that is tested is put over it.
case "$mine" in *LibraryOfBefore*|*testLeavingDrive*)
  make=UseTests/testMakeLibrary; over=$pad; case "$mine" in *testPhoneLibraryOfBefore*) make=NewTests/testPhoneMakeLibrary; over=$phone ;; esac; case "$mine" in *testLeavingDrive*) make=UseTests/testMakeDrive ;; esac
  touch $N/over
  git clone -q https://github.com/sasha720709/Squared-Notebook /tmp/old && git -C /tmp/old checkout -q $(cat ../kit/before.txt) && python3 ../kit/prepare.py /tmp/old ../kit > /dev/null 2>&1
  (cd /tmp/old && xcodebuild build-for-testing -quiet -project SquaredNotebook.xcodeproj -scheme SquaredNotebook -destination "id=$pad" -derivedDataPath /tmp/dd-old ENABLE_USER_SCRIPT_SANDBOXING=NO > /tmp/old.log 2>&1 || grep -E "error:" /tmp/old.log | sort -u > $N/out/old-failed.txt
   xcrun simctl boot $over 2>/dev/null; xcrun simctl bootstatus $over > /dev/null
   xcodebuild test-without-building -project SquaredNotebook.xcodeproj -scheme SquaredNotebook -destination "id=$over" -derivedDataPath /tmp/dd-old -parallel-testing-enabled NO -only-testing:Hands/$make > /tmp/made.log 2>&1
   grep -E "^Test Case .*(passed|failed)|error: |TEST EXECUTE" /tmp/made.log > $N/out/made.txt) ;;
esac
if [ "$STEP" = run ]; then
  pads=$(echo "$mine" | grep -v testPhone); some=$(echo "$mine" | grep testPhone)
  [ -z "$pads" ] || one $PART $pad $pads; [ -z "$some" ] || if [ -s ../kit/phones.txt ]; then phones $some; else one phone $phone $some; fi
elif [ -s ../kit/which.txt ] && grep -q "^$PART " ../kit/phones.txt 2>/dev/null; then phones $mine
elif [ -s ../kit/which.txt ]; then
  on=$pad; case "$mine" in
    # Pictures for the App Store: the largest iPad, or an iPhone of 1206 x 2622, at 9:41 with a full battery. One Mac takes only one of the two.
    *Hands/Pictures*) case "$mine" in *testPhone*) on=$(find_one "iPhone 17 Pro (") ;; *) on=$(find_one "iPad Pro 13") ;; esac
      echo "pictures on $(xcrun simctl list devices available | grep "$on")" > $N/out/device.txt
      xcrun simctl boot $on 2>/dev/null; xcrun simctl bootstatus $on > /dev/null
      xcrun simctl status_bar $on override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 ;;
    *testPhone*) on=$phone ;;
  esac
  pads=$(echo "$mine" | grep -v testPhone); some=$(echo "$mine" | grep testPhone)
  if [ -n "$pads" ] && [ -n "$some" ]; then one $PART $pad $pads; one phone $phone $some; elif [ -n "$mine" ]; then one $PART $on $mine; fi
else
  case $PART in
    inside) one inside $pad -only-testing:Inside; one hands $pad $(hands 0 3 6) ;;
    # Windows last and by themselves: a small window stays small for the next test.
    use) one use $pad $(hands 1 4 7); one windows $pad $U/testTabsHome $U/testWindow $U/testWindowWidths ;;
    random) one random $pad $M/testHome $M/testNotebook $M/testWhiteboard; one hands $pad $(hands 2 5) ;;
    more) one more $pad $M/testWithSlides $M/testWithBadAnswers; one phone $phone $M/testPhone $U/testPhoneReads $U/testPhoneHeader; one hands $pad $(hands 8 9) ;;
  esac
fi
