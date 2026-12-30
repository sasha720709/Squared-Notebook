# Squared

A small iPad notebook: Apple Pencil, pages with templates, and Claude or Gemini for
whatever you circle. PDFs and PowerPoint slides become pages to write on. The app draws
the slides itself (`SquaredNotebook/Slides`), as they are when nothing is left to click.

Folders, notebooks and files are on the device and in the user's own iCloud
(`SquaredNotebook/ICloud.swift`), so that they come back after the app was deleted and are on
all devices. The iPhone app gets the notebooks from there: it reads them, asks about them, scans
and imports, but doesn't write by hand. In the Apple developer account this needs
the container `iCloud.com.sasha.squarednotebook`, and iCloud switched on for the app ID with it.

Every push to `main` builds the app on GitHub's Mac and sends it to TestFlight
(`.github/workflows/testflight.yml`). It needs these repository secrets
(Settings → Secrets and variables → Actions):

| Secret | What it is |
|---|---|
| `APP_STORE_CONNECT_KEY_ID` | the key's ID |
| `APP_STORE_CONNECT_ISSUER_ID` | the issuer ID, above the list of keys |
| `APP_STORE_CONNECT_PRIVATE_KEY` | the whole text of the `.p8` file |
| `APPLE_TEAM_ID` | ten characters, on the Apple Developer membership page |
| `GOOGLE_CLIENT_ID` | the client ID of the Google project's iOS client, to bring over what older builds kept on Drive |

Apple's Xcode Cloud can build it too: `ci_scripts` prepares the code and looks at the finished app.
Its workflow needs only the variable `GOOGLE_CLIENT_ID`. `Podfile.lock` and `Package.resolved` (in
`SquaredNotebook.xcworkspace`) must be committed whenever a package changes, or that build stops.

The App Store Connect key is a team key with the Admin role: Apple then signs the
build with a certificate it keeps, so none is stored here. The bundle ID is
`com.sasha.squarednotebook`.

Google Drive is on its way out. Older builds kept notebooks and files there, so this one still
brings over what is only there (`SquaredNotebook/Leaving.swift`). It only looks and downloads.
Once everybody has had such a build, `Leaving.swift`, `Drive.swift`, `Google.swift`, the client ID
and its key in `Info.plist` can go.

The API key of Claude or Gemini is not a secret of this repository. You enter it
in the app, and it stays in the Keychain of that device.
