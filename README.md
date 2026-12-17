<p align="center">
  <img src="Icon/AppIcon.png" width="128" alt="Glance Translate icon">
</p>

<h1 align="center">Glance Translate</h1>

<p align="center">
  Select text in any Mac app and see the translation in a popup.<br>
  Make it shorter, simpler, formal or casual, then paste it back with one key.
</p>

<p align="center">
  <img src="docs/screenshots/popup.png" width="560" alt="Translation popup">
</p>

## Features

- **Works everywhere.** Safari, Chrome, Arc, Notes, Mail, Slack, PDFs and more.
- **Many ways to start.** A small Translate button after you select text, ⌘C twice, a keyboard shortcut (⌥T by default), or right-click → Services.
- **Keeps formatting.** Bold, italic, links and lists stay the same in the translation, and when you copy or paste it.
- **Live text.** The translation appears word by word as the AI writes it.
- **Rewrite buttons.** Shorter, Simpler, Formal, Casual and Explain. You can edit every prompt.
- **Replace.** Press ⌘↩ to paste the result over the text you selected.
- **Reader view for long text.** The original and the translation side by side.
- **Translate a screenshot.** Press ⇧⌥T, drag a box around any text on the screen (an image, a video, a PDF) and see it translated. The text is read on your Mac.
- **Choose your AI.**
  - Apple Translation: on your Mac, free, no key, no setup. Translate only.
  - Google Gemini: free tier available.
  - Anthropic Claude.
  - Apple Intelligence: on your Mac, free and private.
  - A local model through Ollama or LM Studio.
- **Drag and drop.** Drop text, a text file or a PDF on the popup or on the menu bar icon to translate it.
- **History.** Your last 200 translations are saved on this Mac. Search them, copy them, or open one again without a new request. You can turn it off.
- **Private by design.** Your text goes only to the AI you choose. History stays in a private file on your Mac.

<p align="center">
  <img src="docs/screenshots/reader.png" width="720" alt="Reader view with original and translation side by side">
</p>

<p align="center">
  <img src="docs/screenshots/popup-dark.png" width="560" alt="Popup in dark mode">
</p>

## What's new in 1.5

- **Rebuilt with The Composable Architecture (TCA).** Same features, cleaner code split into folders.
- **Standard localization.** Strings live in Xcode String Catalogs. The Python generator is gone.
- **Fix:** History → Open now shows the saved result instead of translating again.
- **Fix:** the right-click Services menu title is now translated.

## What's new in 1.4

- **28 languages.** The app follows your Mac's language: Arabic, Chinese (Simplified and Traditional), Czech, Dutch, French, German, Greek, Hebrew, Hindi, Hungarian, Indonesian, Italian, Japanese, Kazakh, Korean, Polish, Portuguese (Brazil and Portugal), Romanian, Russian, Spanish (Spain and Latin America), Swedish, Thai, Turkish, Ukrainian and Vietnamese. The translations were written by an AI and may need a native check. To fix one, edit `Localizable.xcstrings` in Xcode.
- **Apple Translation is separate from AI models.** The new **Translation** page in Settings has two choices. You pick the languages to download, and nothing downloads on its own.
- **Faster screenshot translate.** The popup opens at once with a loader while the text is read.

## What's new in 1.3

- **Translate a screenshot.** Press ⇧⌥T (you can change it in Settings → General), drag a box around any text on the screen and it is translated. Needs the Screen Recording permission. The text is read on your Mac with Apple's text recognition.
- **Apple Translation, no key needed.** A new provider that uses the translation built into macOS 15 or later. Free and private. It is the default on Macs without Apple Intelligence. It only translates, so the rewrite buttons are hidden while it is selected.
- **OpenAI** is now a provider too.
- **Better language detection.** The app now finds the language of your text on the Mac, instead of asking the AI to guess. If the text is already in your target language, it is translated into your fallback language. The popup shows the language of the result.
- **Drag and drop.** Drop text, a text file, a Word/RTF/HTML file or a PDF on the popup, or on the menu bar icon.
- **Translation history.** A new **History** page in Settings, and **History…** in the menu bar menu. Saved between launches. Turn it off in the same place.

## Settings

| AI provider | Languages |
| --- | --- |
| <img src="docs/screenshots/settings-ai.png" alt="AI provider settings"> | <img src="docs/screenshots/settings-languages.png" alt="Language settings"> |

| Prompts | General |
| --- | --- |
| <img src="docs/screenshots/settings-prompts.png" alt="Prompt settings"> | <img src="docs/screenshots/settings-general.png" alt="General settings"> |

## Requirements

- macOS 14 or later.
- Apple Intelligence needs macOS 26 on an Apple silicon Mac.
- Xcode 16 or later and [xcodegen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) to build. Swift packages (TCA) are fetched on the first build.

## Build and run

```bash
./build.sh            # build and run from the project folder
./build.sh build      # build only
./build.sh install    # copy to /Applications (needed for the right-click Services menu)
./build.sh dmg        # make dist/GlanceTranslate-<version>.dmg for Apple silicon and Intel Macs
```

### Installing from the DMG

Open the DMG and drag **Glance Translate** onto **Applications**.

The app is not notarized by Apple, so the first time you open it macOS says it can't check it.
Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. You only need to do this once.
(Notarizing needs a paid Apple Developer account. With one, set `SIGN_ID` to your Developer ID and notarize the DMG with `xcrun notarytool`.)

The app lives in the menu bar. On first launch, open **Settings → General** and click **Grant Access**. The app needs Accessibility permission to read the text you select and paste the result back.

### Updates

The app checks GitHub Releases once a day. Use **Check for Updates…** in the menu bar, or **Settings → General → Updates**, then click **Install & Restart**.
Accessibility stays allowed across updates, because every version is signed with the same certificate.
The update is installed only if it's signed by that same certificate.

### Signing

`build.sh` signs with a self-signed certificate named **Glance Translate** from your login keychain, if it's there. Otherwise it signs ad-hoc, and macOS asks for Accessibility again after every build.
Keep this certificate (export it from Keychain Access as a backup). Releases signed with a different certificate can't update older ones in place.

To publish an update: raise `CFBundleShortVersionString` in `Info.plist`, run `./build.sh dmg`, and create a GitHub release with a tag like `v1.1` that includes the DMG.

Then pick an AI in **Settings → Translation**. For Gemini or Claude, paste your own API key.

## Notes

- **API keys** are saved on your Mac in `~/Library/Application Support/Glance Translate/keys.json`, which only your user account can read. They are sent only to the provider you choose.
- **Rebuilds and permission.** Builds are signed ad hoc, so macOS may ask for Accessibility permission again after a rebuild. To keep the permission, sign with your own certificate: `SIGN_ID="Apple Development: …" ./build.sh`.
- **App icon.** The icon is drawn in code. To change it, edit `Icon/make_icon.swift` and run `swift Icon/make_icon.swift`.

## Project layout

```
Sources/GlanceTranslate/
  App/           app start, AppDelegate (menu bar shell), AppFeature (root reducer)
  Features/      one folder per screen, each with a Feature (reducer) and a View
    Popup/       the translation popup
    Settings/    settings window and its panes
    History/     saved translations
    Updates/     update check (direct edition only)
    Onboarding/  first launch
    Notice/      small alert windows
    Triggers/    Translate button, copy twice, global shortcut
  Clients/       the outside world as TCA dependencies: AI, keys, text, OCR, updater…
  Models/        plain data types
  Persistence/   @Shared storage for settings and history
  Utilities/     rich text, language detection, dropped content
  Resources/     Localizable.xcstrings, ServicesMenu.xcstrings
Tests/           unit tests
```

## More

- [Languages](LOCALIZATION.md)
- [Privacy Policy](PRIVACY.md)
- [Terms of Use](TERMS.md)
- [App Store edition](APPSTORE.md)
