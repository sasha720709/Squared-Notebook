# bash engines.sh: the page's text functions in both engines, on a Mac. Says where they don't agree.
cd "$(dirname "$0")" && node engines.js > /tmp/run.js && node /tmp/run.js > /tmp/v8.txt
/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc /tmp/run.js > /tmp/webkit.txt 2>&1
grep TOOK /tmp/v8.txt /tmp/webkit.txt; grep -v TOOK /tmp/v8.txt > /tmp/a.txt; grep -v TOOK /tmp/webkit.txt > /tmp/b.txt
diff /tmp/a.txt /tmp/b.txt | head -20 | cut -c1-200; echo "engines: $(wc -l < /tmp/b.txt | tr -d ' ') texts, $(diff /tmp/a.txt /tmp/b.txt | grep -c '^>') not the same"
