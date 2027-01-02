Fills in the drafts of the App Store page. A push runs what `mode.txt` says. It never submits.

- `read`: prints what is there. Set it back to this afterwards.
- `fill`: writes `texts.json`. Texts changed by hand since the last time (`before.json`) are left alone.
- `pictures`: puts `pictures/ipad/*.png` (2064 x 2752) and `pictures/iphone/*.png` (1206 x 2622) on the page, in the order of their names. RGB without alpha. `uploaded.json` lists the MD5 sums of what was put there before, which may be replaced. The upload was tried and works.
- `build`: lists the builds of version 1.0. `build 210` puts that one on the page.
- `release MANUAL` or `release AFTER_APPROVAL`: whether an approved version waits.
- `submit <version> <build>`: sends that version to Apple's review. Only with Sasha's yes for exactly that one.
- `swap`: changes single places in the notes for the reviewer (`swap.json`), without showing the rest.
- `testers 214 215`: whether TestFlight offers these builds.
- `notes`, `key`, `amend`: the notes for the reviewer. They hold a test key: never print, save or replace them. `amend` adds `more.txt`.

The branch must not begin with "store": Xcode Cloud builds the app from every branch that does.
