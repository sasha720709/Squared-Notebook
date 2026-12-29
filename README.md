# Squared

A small iPad notebook: Apple Pencil, pages with templates, and Claude or Gemini for
whatever you circle. PDFs and PowerPoint slides become pages to write on. The app draws
the slides itself (`SquaredNotebook/Slides`), as they are when nothing is left to click.
Folders, notebooks and documents live in the folder “Squared” on your Google Drive; the
iPhone app reads them from there.

They are also kept in the user's own iCloud (`SquaredNotebook/ICloud.swift`), with or without
Drive, so that they come back after the app was deleted. In the Apple developer account this needs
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
| `GOOGLE_CLIENT_ID` | the client ID of your Google project's iOS client, for Google Drive |

Apple's Xcode Cloud can build it too: `ci_scripts` prepares the code and looks at the finished app.
Its workflow needs only the variable `GOOGLE_CLIENT_ID`. `Podfile.lock` and `Package.resolved` (in
`SquaredNotebook.xcworkspace`) must be committed whenever a package changes, or that build stops.

The App Store Connect key is a team key with the Admin role: Apple then signs the
build with a certificate it keeps, so none is stored here. The bundle ID is
`com.sasha.squarednotebook`.

For Google Drive, make a Google Cloud project, switch on the Google Drive API in it, and
create an OAuth client of the type iOS with the app's bundle ID. Without the client ID the
app builds and works on the iPad alone. A client ID isn't a password, but it isn't in the
code either.

The API key of Claude or Gemini and the sign-in to Google are not secrets of this repository. You enter them
in the app, and they stay in the Keychain of that device.
