# Mac App Store edition

`./build.sh appstore` builds a second edition of the app for the Mac App Store. The normal build (DMG, GitHub) is unchanged.

## What is different

| | Direct (DMG) | App Store |
| --- | --- | --- |
| Sandbox | no | yes (`AppStore.entitlements`) |
| Read the selected text | Accessibility | no. Copy first, then press the shortcut |
| Translate button, ⌘C twice, Replace | yes | removed |
| Right-click → Services, drag and drop, screenshot | yes | yes |
| Self-update from GitHub | yes | removed (the App Store updates the app) |
| API keys | private file | Keychain |

The edition is chosen at compile time with `-DAPPSTORE`. The App Store binary has no Accessibility, key simulation or updater code.

## Open in Xcode

```bash
open GlanceTranslate.xcodeproj
```

Two schemes: **Glance Translate** (direct) and **Glance Translate (App Store)**. To upload, pick the App Store scheme, then Product → Archive → Distribute App → App Store Connect. Xcode handles the certificates and the profile for team `T9ZCYF5F85`.

The project is generated from `project.yml`. After you add or remove a source file, run `xcodegen generate` (`brew install xcodegen`).

## What you still need to do

1. Join the Apple Developer Program ($99/year).
2. In the developer portal, register the App ID `tisobyn.GlanceTranslate`. The App Store edition uses this id on purpose, so it does not share settings with the direct download. Change it with `BUNDLE_ID=...`. Team ID `T9ZCYF5F85` is the default (`TEAM_ID=...` to change).
3. Create these in Certificates, IDs & Profiles: "Apple Distribution", "Mac Installer Distribution", and a Mac App Store provisioning profile for the App ID.
4. In App Store Connect, create the app, set the price ($4.99 tier), and add the privacy policy and support URLs from the website.
5. Build the upload package:

```bash
APPSTORE_SIGN_ID="Apple Distribution: Your Name (TEAMID)" \
INSTALLER_ID="3rd Party Mac Developer Installer: Your Name (TEAMID)" \
TEAM_ID=TEAMID \
PROFILE=/path/to/GlanceTranslate.provisionprofile \
./build.sh appstore
```

6. Upload `dist/GlanceTranslate-<version>-appstore.pkg` with Transporter.
7. Fill in the listing: screenshots, description, keywords, category (Productivity), age rating, privacy answers ("Data not collected").

## Review notes to paste in App Store Connect

- The app needs no account. Apple Translation and Apple Intelligence run on the Mac.
- Cloud engines (Gemini, Claude, OpenAI) are optional and use the user's own API key.
- Screen Recording is requested only when the user presses the screenshot shortcut, to read text in the area they choose.
- To test without a key: choose "Apple Translation" in Settings → Translation, copy some text, and press ⌥T.

## Test locally

`./build.sh appstore` signs a local test copy with the sandbox on, so you can check it before you have the Apple account. Open it from `build.noindex/appstore/`.
