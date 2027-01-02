# Night tests

This branch holds only tests. The app is on `main`, and nothing here changes it or sends a build.

A push to `night` starts the workflow. It takes the newest `main`, makes a copy that talks to a stand-in (`stub.py`) instead of the internet, and runs:

- `Inside`: tests that call the app's own code (files, names, pages, search, slides, keys, damaged data).
- `Hands/UseTests`: goes through the app like a person, with pictures. `inside` and `use` take a third of them each, the other two parts share the rest.
- `Hands/NewTests`: the same for what came on the last day of 2026. The made-up university is `campus.py`, and the made-up AI that uses the app's tools `deeds.py`: "Delete Waves", "Two rows", "Write a summary". Launch arguments: `-moodle <token>`, `-withkey kimi:sk-demo`.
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

## Fingers in the simulator

- `touch` sends at most 30 places a second. With 60 or more, a movement collapses into about 10 ms, and gestures look broken that are not.
- When a second finger lands later than the first, the simulator lifts one finger and lands it again. Such a test proves little. Both fingers at once are honest.
- The sheet for a new notebook remembers what was chosen last, so `make` always chooses the direction.
- A list tile has two buttons with the same name, its picture and its title.
- A quick wavy line with the pen can count as scratching out. Use `line` to write near other ink.
- One app over an older one: `before.txt` holds the older commit. `testMakeLibrary` and `testMakeDrive` run in the older app first, `testLibraryOfBefore` and `testLeavingDrive` in the newer one. Each of the two needs a run of its own, without `Inside` tests, and is not in a normal night.
- A step of the window by a slow pull. A busy Mac can take 15 seconds to answer, so only a sample of the app tells a hang from a slow Mac.

## Other ways to run

- Branches `night-b`, `night-c`, `night-d` run the same as `night`, each on its own. At most four Macs together. A push cancels the run of that branch.
- `night-e` builds as usual and runs on the newest system (27), only the part `random`.
- Words in the commit message: `one part` runs only `random`, `two parts` runs `inside` and `random`, `[skip ci]` nothing.
- `old.txt` with `random 18.6` uses an older system for that part. `phones.txt` with lines like `random iPad mini (A17 Pro)` or `random iPhone SE (3rd generation)` runs the tests on each of those devices. Remove both afterwards, like `which.txt` and `before.txt`.
- `still-*.txt` in the results: where the app was when it said itself that it stands still (2 seconds without an answer from the main thread).
- `busy-*.txt` in the results: where the app was when it used a whole processor for 40 seconds. `asked-*.txt`: where it was when a window test had no answer after 3 seconds. `asked-load.txt`: how busy the Mac was.

## When the picture stands still on 26.5
A whiteboard that is pinched far out can stop `SimMetalHost`, the process with which the simulator draws on the Mac: an assertion in `AppleParavirtGPUMetalIOGPUFamily`, the graphics driver of virtual Macs. Every test after it on that simulator then fails with "Timed out while requesting screenshot". Look for `SimMetalHost*.ips` in `crashes` first; if it is there, run the other tests again alone. Since 6b7c24c (fewer layers for the dots) it is rare. `testPinchedThingsFarAway` and `testPinchedWordFarAway` provoke it, so the night leaves them out; run them by name.
