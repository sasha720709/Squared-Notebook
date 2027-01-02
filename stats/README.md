The statistics of Open Write: https://stats.open-write.app, a Cloudflare Worker of its own (`stats`) with a D1 database (`stats`). It has nothing to do with `cloud/`.

- The app sends counts to `/count`: no name, no number of a person or a device, nothing that was written. Every message only adds to sums. What each means is at the top of `src/index.js`, and the app's side is `SquaredNotebook/Tally.swift`. A new feature needs its name in both, and in `FEATURES` of `src/page.js`.
- Because nobody has a number, the app says itself what only it can know: how many days ago it was first opened, and whether it is opened for the first time this week, this month, or in this week of its life.
- Downloads, countries, visits of the store page and deletions come from Apple, three times a day (`src/apple.js`). The key is entered on the page and kept locked with the secret `LOCK`.
- Who may look: a browser that was let in with a link, which works once. Settings on the page makes links. To make the first one, put the SHA-256 of 64 random hex digits into `doors` as `link`; the link is the address, `/#` and the digits.
- `npm test` plays the app, a browser and Apple on this computer.
- Nothing here is uploaded by a push. Uploads need `keep_bindings: ["secret_text"]`, or Apple's key has to be entered again.
