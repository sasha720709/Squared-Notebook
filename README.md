# Squared

A small iPad notebook: squared pages, Apple Pencil, and Claude for whatever you circle.
Folders, notebooks and documents live in the folder “Squared” on your Google Drive; the
iPhone app reads them from there.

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

The App Store Connect key is a team key with the Admin role: Apple then signs the
build with a certificate it keeps, so none is stored here. The bundle ID is
`com.sasha.squarednotebook`.

For Google Drive, make a Google Cloud project, switch on the Google Drive API in it, and
create an OAuth client of the type iOS with the app's bundle ID. Without the client ID the
app builds and works on the iPad alone. A client ID isn't a password, but it isn't in the
code either.

The Claude API key and the sign-in to Google are not secrets of this repository. You enter them
in the app, and they stay in the Keychain of that device.
