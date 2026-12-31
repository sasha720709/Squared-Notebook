# Squared

A small iPad notebook: Apple Pencil, pages with templates, and Claude or Gemini for
whatever you circle. PDFs and PowerPoint slides become pages to write on. The app draws
the slides itself (`SquaredNotebook/Slides`), as they are when nothing is left to click.

Folders, notebooks and files are on the device and in the user's own iCloud
(`SquaredNotebook/ICloud.swift`), so that they come back after the app was deleted and are on
all devices. The iPhone app gets the notebooks from there: it reads them, asks about them, scans
and imports, but doesn't write by hand. In the Apple developer account this needs
the container `iCloud.com.sasha.squarednotebook`, and iCloud switched on for the app ID with it.

Apple's Xcode Cloud builds every push to `main` and sends it to TestFlight. `ci_scripts` prepares the
code and looks at the finished app. A push to the branch `store` becomes the version for the App Store
there, with the number in `ci_scripts/store-version`. The same workflow does both. The workflow itself
is in App Store Connect, under Xcode Cloud, and Apple keeps the certificates. The bundle ID is
`com.sasha.squarednotebook`.

- `Podfile.lock` and `Package.resolved` (in `SquaredNotebook.xcworkspace`) must be committed whenever a
  package changes, or the build stops.
- The Apple developer account needs at least one registered device. Xcode Cloud also signs the app for
  installing it directly, and without a device that fails, and the build with it.
- The variable `GOOGLE_CLIENT_ID` in the workflow is optional: the client ID of the Google project's iOS
  client. Only with it can a build bring over what older builds kept on Drive.

Google Drive is on its way out. Older builds kept notebooks and files there, so a build with
`GOOGLE_CLIENT_ID` still brings over what is only there (`SquaredNotebook/Leaving.swift`). It only looks and downloads.
Once everybody has had such a build, `Leaving.swift`, `Drive.swift`, `Google.swift`, the client ID
and its key in `Info.plist` can go.

The API key of Claude or Gemini is not a secret of this repository. You enter it
in the app, and it stays in the Keychain of that device.
