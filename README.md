Fills in the drafts of the App Store page. `texts.json` holds the texts, made from the project's store texts.
`mode.txt`: `read` prints what is there, `fill` writes every text that differs and reads it all back.
`notes` puts in the reviewer notes, only when there are none: later ones hold a key and must never be printed.
`before.json` is what was written last time: texts changed by hand since then are left alone.
A push runs it. Set it back to `read` afterwards, or a later push overwrites what was changed by hand. It never submits.

The branch must not begin with "store": Xcode Cloud builds the app from every branch that does.
