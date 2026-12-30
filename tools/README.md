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
- `iphone home`, `iphone hello`: the app as on an iPhone (`ways.py` changes `Phone.here` and `LibraryView.pad` when `iphone` is among the words): the home screen as it comes, moved up, pulled down and searching, folders, a notebook and its jumping sign, or the welcome in many sizes and languages. With `island` the room above is that of an iPhone with a Dynamic Island. Dynamic Type does nothing on a Mac.
- `shelf`: the iPad's home screen with notebooks, in a wide and a narrow window, and a folder.
- `pic.py 1 out.png`: joins the pictures that the first Mac has sent. `words3.py <base> <ours> <theirs> <file>`: joins the texts of two branches by their keys, where git finds a conflict in `Localizable.xcstrings`. The words are compiled along, so `.environment(\.locale, …)` shows any language.
- `iphone back [island]`: the way back from a notebook to the home screen. `iphone inside [key] [earlier]`: what is inside a notebook on an iPhone: asking, the pages as a sheet, a typed page, the settings and the AI. `key`: as if somebody had saved a key for Claude. `earlier`: with the earlier answers open.
- `move`, `move notability`: the page about moving from another app, in four languages.
- `arrange`: the editor of the bar. SwiftUI's gestures don't hear the made-up fingers of `fingers.swift` (touches reach the hosting view, but no `DragGesture`). So `ways.py` takes what the editor does in `.onChanged` and `.onEnded` out as two functions, and the check feeds them the movements, with their speed. The page "What's new" is drawn too, and every sign on it has to exist.
- `models`, `models small`: the AIs on this device in the settings, for a device with 8 and with 4 GB. In `small`, "after it was deleted" is expected: there is only one.
- `iphone inside` found that a sheet may ask for its content once before it has the environment (`Overview` had no store and the program ended). Give such a sheet its `.environment(store)` itself.
- `icloud`: a pretend iCloud (`try/icloud.swift`). `Sky` is the folder that the app takes for iCloud, `Gadget` a device with files and settings of its own, `Wire` lets the copies of several devices meet as iCloud does, with two versions where both have written. It tries bars from before, the setup after a reinstall, the welcome notebook, and "storms": devices that write, rename and ask in whatever order, with and without a connection. No stroke may get lost, and every device has to end up with the same. `calm` and `one` must end with a single notebook; in `storm` a few needless copies are all right. Run it after every change in `ICloud.swift` and `Setup.swift`: it found that one of two versions could disappear.
- `guide`: the five pages of the welcome notebook, live and printed (in another language: `-AppleLanguages (he)` at the end of the line). `guide slow`: how soon their ink appears. Only the very first page after the start is slow on these Macs.
