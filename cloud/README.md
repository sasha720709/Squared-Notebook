# The cloud between Claude and the app

Claude calls connectors from Anthropic's servers and can't reach an iPad. So both meet here, in one Cloudflare Worker.

- **The app** (`SquaredNotebook/Remote.swift`) keeps a line open while it is on the screen, does what Claude asks for and answers. When it is left, it sends the open page along.
- **Claude** gets the tools in `src/tools.ts` under `/mcp`. They are done by the app itself, with the same code as for the AI inside it (`Hands.swift`).
- **Nobody has an account.** Each device has a secret. When Claude is connected, the user types in a short code that the app shows.
- **What is kept**, for each person apart: the last page for a day, the list of the notebooks and what waits for the app for a week, and hashes of Claude's keys. Switching it off in the app deletes all of it.

`npm install`, then `npm test` runs everything on this computer and plays both sides. `npm run check` checks the types. `npm run deploy` publishes it; `ORIGIN` in `wrangler.jsonc` has to be its address by then, and `Remote.home` in the app too.
