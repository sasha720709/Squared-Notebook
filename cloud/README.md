# The cloud of Open Write

One Cloudflare Worker with two jobs: it keeps the notebooks of people who want them in our own cloud, and it is where Claude and the app meet. Claude calls connectors from Anthropic's servers and can't reach an iPad.

## Claude

- **The app** (`SquaredNotebook/Remote.swift`) keeps a line open while it is on the screen, does what Claude asks for and answers. When it is left, it sends the open page along. With an account an iPad and an iPhone may both have a line: Claude asks the one that was used last (the app says `here` while something is written or read on it), and what only an iPad has, such as the toolbar, goes to that one.
- **Claude** gets the tools in `src/tools.ts` under `/mcp`. They are done by the app itself, with the same code as for the AI inside it (`Hands.swift`). With the app closed, Claude reads the notebooks that are kept here, and what it changes waits for the app; until then it is laid over what is kept (`library` in `src/person.ts`).
- **Without an account** each device has a secret. When Claude is connected, the user types in a short code that the app shows. Kept are, for each person apart: the last page for a day, the list of the notebooks and what waits for the app for a week, and hashes of Claude's keys. Switching it off in the app deletes all of it.

## Whole notebooks

- **An account** is who Apple or Google says somebody is (`src/account.ts`): a hash of that leads to a random number, and the app gets a key for its device. Several ways can lead into one account. No name and no email address are kept.
- **Everything is locked by the app** before it is sent, with a key for each person. That key lies here locked too, with the secret `MASTER` of the Worker. So whoever finds the storage can read nothing, but we could: Claude's questions are answered here, and that takes opening a page for a moment. Never promise anything else.
- **A thing** is a notebook, a folder, a file or the settings. It has a small `head` for lists, a `value` that says which parts it is made of, and `pages` with the text of each page, for Claude. The app says which state it changes (`base`); if another device was first, it is told so and nothing is written over (`src/vault.ts`).
- **The large parts** (ink, pictures, PDFs) lie in R2, bucket `notebooks`, in the European Union. A part never changes, so what stays the same is never sent twice.
- **Older states**, one for each hour, and deleted things stay for 30 days.
- **It stops by itself** at `EACH` bytes for a person and `ROOM` for all of them together, so that R2 costs nothing until somebody decides that it may. Cloudflare has no such stop for R2.

If `MASTER` is lost, everything is lost. It has to be kept in a second place.

**Who pays:** the app brings what Apple has signed (`POST /app/cloud/paid`), and Apple itself sends what changes (`POST /apple`, entered in App Store Connect as Server Notifications, version 2). `SOLD` says who is asked: nobody (empty), only who has an app that sends `X-Sells` (`app`), or everybody (`yes`). Without a subscription everything can still be read and deleted.

**Signed in with Apple:** with the secrets `APPLE_KEY` (the text of the .p8 file), `APPLE_KEY_ID` and `APPLE_TEAM`, deleting an account also ends the sign-in at Apple.

## Trying and publishing

`npm install`, then `npm test` runs everything on this computer and plays Apple, Google, two iPads and Claude. `npm run check` checks the types. `npm run deploy` publishes it; `ORIGIN` in `wrangler.jsonc` has to be its address by then, and `Remote.home` in the app too. Before the first time: `wrangler r2 bucket create notebooks --jurisdiction eu` and `wrangler secret put MASTER` (32 random bytes in hex).
