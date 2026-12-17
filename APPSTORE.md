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

## Apple review check (December 2026)

Checked against the App Review Guidelines (2.1, 2.3, 2.4.5, 2.5, 4.1, 4.2, 5.1.1, 5.1.2).

| Rule | Status |
| --- | --- |
| 2.4.5(i) sandbox | Done. The sandbox is on and a sandboxed launch showed no denials. |
| 2.4.5(ii) one self-contained bundle | Done. |
| 2.4.5(iii) no auto-launch without consent | Done. "Open at login" is a switch the user turns on. |
| 2.4.5(iv), 2.5.2 no downloaded code | Done. Apple's Translation framework downloads language data, not the app. |
| 2.4.5(vii) updates only through the App Store | Done. The App Store build has no updater. |
| 2.5.1 public APIs only | Done. No private API. |
| 2.5.14 screen recording needs consent and a visible sign | Done. Only after the user presses the shortcut and drags a box. macOS asks for Screen Recording. |
| 5.1.1(i) privacy policy link in the app and in App Store Connect | Done. Settings → General → About, and `privacy_url.txt`. |
| 5.1.1(i) policy covers retention, deletion, withdrawing consent | Done in `PRIVACY.md`. |
| 5.1.2(i) permission before sharing text with third-party AI | Done. An Allow / Don't Allow prompt names the cloud engine before the first send. |
| 2.1 demo and review notes, working URLs | Notes written. Replace the phone number in `review_information/phone_number.txt`. |
| 2.3 accurate metadata | Listing matches the App Store edition. Screenshots must show it too, so do not use the old ones with the Gemini screen. |
| 3.1.1 no outside purchases | Done. The App Store build has no price labels and no links to get API keys or other apps. |
| 4.2 minimum functionality | Fine: popup, screenshot OCR, drag and drop, history, reader view. |

Risks to know about:

- App Review may still ask about the screenshot feature or the clipboard flow. The review notes explain both.
- Mentioning Google, Anthropic, OpenAI, Ollama and LM Studio in the description is accurate and says what the app works with. If review objects, remove the names and keep "optional cloud engines".
- On macOS 14 the default engine needs an API key. A reviewer on macOS 15 or later gets Apple Translation. The notes say so.

## Upload with fastlane

Same idea as Sana. Needs fastlane (`brew install fastlane`).

```bash
cp ../Sana/fastlane/.env fastlane/.env   # same API key; then add the 3 signing lines from .env.example
fastlane metadata   # listing text, screenshots, review info
fastlane upload     # builds the .pkg and uploads it
```

`fastlane release` does both. Nothing is submitted for review; press the button in App Store Connect.
`AppStore/metadata/review_information/phone_number.txt` is not in git. Keep it on this Mac.
