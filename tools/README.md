Scripts for the fast checks without an iPad. They expect the app's repository at `/home/claude/squared-notebook`, this
branch as a worktree at `/tmp/sym` and the branch `compiles` as one at `/tmp/chk`.

- `strip.sh`: copies the app's own code (`R=<folder>` for another working copy) beside the small program, commits and
  pushes. Each line of `what.txt` gets a Mac of its own; the matrix in the workflow has to have as many lines.
- `two.sh 200`: waits for it, and puts what the Macs say into `/tmp/ink_1.log`, `/tmp/ink_2.log` and so on.
- `try.sh <folder>` and `c.sh 1`: compile a working copy on `compiles`, and what came of it. `WORDS 0` has to be there.
- `wait.sh 14`: the TestFlight build of `origin/main`. `any.sh 50 <run> <run>`: waits until one of the runs is done.
- `more/fingers.swift`: real touches with one, two and three fingers. Copy it to `try/` to use it. It needs
  `StripView.zooms`, which only the branch `own-fingers` has.
- In `soaks` the pen is black at the start, and black never gets lost: "a line on the bar would get lost" is expected.
- `hello`: the first start, from the welcome over the home screen to the jumps, and the welcome in several sizes. These Macs have "Reduce motion" on; `ways.py` switches that off for the welcome. `hello heads`: the head of a small window. Blue glass buttons look pale here because the window isn't active; `traitOverrides.activeAppearance = .active` shows them as on an iPad.
- `colours light`, `colours dark`: a notebook, the AI beside it, the bar editor, a new notebook, Appearance and Settings in three themes each. Switches are blue here where an iPad shows green ones.
