# Squared

A small iPad notebook: squared pages, Apple Pencil, and Claude for whatever you circle.

Every push to `main` builds the app on GitHub's Mac and sends it to TestFlight
(`.github/workflows/testflight.yml`). It needs four repository secrets
(Settings → Secrets and variables → Actions):

| Secret | What it is |
|---|---|
| `APP_STORE_CONNECT_KEY_ID` | the key's ID |
| `APP_STORE_CONNECT_ISSUER_ID` | the issuer ID, above the list of keys |
| `APP_STORE_CONNECT_PRIVATE_KEY` | the whole text of the `.p8` file |
| `APPLE_TEAM_ID` | ten characters, on the Apple Developer membership page |

The App Store Connect key is a team key with the Admin role: Apple then signs the
build with a certificate it keeps, so none is stored here. The bundle ID is
`com.sasha720709.squarednotebook`.

The Claude API key is not a secret of this repository. You type it into the app's
settings, and it stays in the Keychain of that device.
