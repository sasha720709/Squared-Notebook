# Night tests

This branch holds only tests. The app is on `main`, and nothing here changes it or sends a build.

A push to `night` starts the workflow. It takes the newest `main`, makes a copy that talks to a stand-in (`stub.py`) instead of the internet, and runs:

- `Inside`: tests that call the app's own code (files, names, pages, search, slides, keys, damaged data).
- `Hands/UseTests`: goes through the app like a person, with pictures.
- `Hands/MonkeyTests`: presses everything in random order. `seed.txt` decides the order, so a night can be repeated.
- `static.py`: looks through the source.

The four parts (inside, use, random, more) run side by side on four Macs. `which.txt` with lines such as `Hands/UseTests/testPages` runs only those. Empty or missing means all.

If the app changes so that `prepare.py` no longer fits, `out/prepare.txt` says what to follow.

The results are locked with `lock.pem` and pushed to `night-results-<part>`. `bash open.sh <key> <folder>` opens them. The key is not in this repository. Findings are not written here, in the logs or in issues.
