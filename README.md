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

## A night, step by step

1. **Test.** Set `ref.txt` to `main`, remove `which.txt`, put a new number (the date) in `seed.txt`, commit and push to `night`. The four parts take one to two hours.
2. **Read.** Open the results: the `.txt` and `.json` of each part, `notes.txt`, `crashes/`, `static.txt`, and look at the pictures in `shots/` as a person would (cut words, things on top of each other, empty pages). Tell a mistake in a test from one in the app, and repair the test here.
3. **Review.** Read the code that changed on `main` since the night before (`git log`), and one part of the app that was not read lately: lost data, races, what a file or an answer from outside can do, keys, slow work on the main thread.
4. **Fix.** Put fixes on `night-fixes-draft`, made anew from the newest `main`, one commit for each, small and without new features. Commit messages say what is better, not how it could be misused. Never push to `main`.
5. **Check the fixes.** Set `ref.txt` to `night-fixes-draft` and `which.txt` to the tests that failed, push to `night`. Only what passes is handed over: push to `night-fixes-draft` until then, and to `night-fixes` when it has passed, because `night-fixes` may be merged at any time.

A run by day needs the words `by day` in the commit message: then only two Macs work at a time, because GitHub gives five at most and the builds of the app need one too.

`ref.txt` can name a branch for each part, in the order inside, use, random, more. One name counts for all.
