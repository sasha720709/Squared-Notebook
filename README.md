# Squared

A small iPad notebook: Apple Pencil, pages with templates, and Claude or Gemini for
whatever you circle. PDFs and PowerPoint slides become pages to write on. The app draws
the slides itself (`SquaredNotebook/Slides`), as they are when nothing is left to click.

Folders, notebooks and files are on the device and in the user's own iCloud or Google Drive, whichever
they choose in Settings (`Keeping.swift`), so that they come back after the app was deleted and are on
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
- Apple begins within half a minute and then shows it at the commit on GitHub. Now and then it doesn't notice a push,
  and nothing begins later either. Push another commit then, or start the build by hand in App Store Connect.
- The Apple developer account needs at least one registered device. Xcode Cloud also signs the app for
  installing it directly, and without a device that fails, and the build with it.
- `ci_scripts/ci_post_clone.sh` has the client ID of the Google project's iOS client. It isn't a secret. A build
  made in another way has none, and doesn't offer Google Drive.

`Keeper.swift` has the rules for saving and bringing back. `ICloud.swift` and `OnDrive.swift` are the two places,
and `Versions.swift` knows which version of a notebook came out of which. On Drive the app asks only for
`drive.file`: it sees the files that it has made there itself, and nothing else. `Leaving.swift` brings over what
builds before 46 kept on Drive in another way, once somebody signs in to it.

The API key of Claude or Gemini is not a secret of this repository. You enter it
in the app, and it stays in the Keychain of that device.
