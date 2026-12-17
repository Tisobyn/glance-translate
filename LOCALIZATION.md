# Localization

Glance Translate is available in 29 languages (English plus 28). The app follows your Mac's language. To change it, go to System Settings → General → Language & Region → Applications.

| Language | Code | Status |
| --- | --- | --- |
| English | `en` | Source |
| Русский (Russian) | `ru` | Checked on screen |
| العربية (Arabic, right-to-left) | `ar` | Checked on screen |
| Қазақша (Kazakh) | `kk` | AI-written |
| Українська (Ukrainian) | `uk` | AI-written |
| Deutsch (German) | `de` | AI-written |
| Français (French) | `fr` | AI-written |
| Español (Spanish) | `es` | AI-written |
| Español, Latinoamérica (Latin American Spanish) | `es-419` | AI-written |
| Italiano (Italian) | `it` | AI-written |
| Português, Brasil (Brazilian Portuguese) | `pt-BR` | AI-written |
| Português, Portugal (European Portuguese) | `pt-PT` | AI-written, weakest |
| 简体中文 (Simplified Chinese) | `zh-Hans` | AI-written |
| 繁體中文 (Traditional Chinese) | `zh-Hant` | AI-written |
| 日本語 (Japanese) | `ja` | AI-written |
| 한국어 (Korean) | `ko` | AI-written |
| עברית (Hebrew, right-to-left) | `he` | AI-written |
| हिन्दी (Hindi) | `hi` | AI-written |
| Türkçe (Turkish) | `tr` | AI-written |
| Polski (Polish) | `pl` | AI-written |
| Nederlands (Dutch) | `nl` | AI-written |
| Svenska (Swedish) | `sv` | AI-written |
| Bahasa Indonesia (Indonesian) | `id` | AI-written |
| Tiếng Việt (Vietnamese) | `vi` | AI-written |
| ไทย (Thai) | `th` | AI-written |
| Čeština (Czech) | `cs` | AI-written |
| Română (Romanian) | `ro` | AI-written |
| Magyar (Hungarian) | `hu` | AI-written |
| Ελληνικά (Greek) | `el` | AI-written |

"AI-written" means a native speaker has not reviewed it yet. Fixes are welcome.

## How it works

It is a normal Xcode String Catalog.

- `Sources/GlanceTranslate/Resources/Localizable.xcstrings` holds all app strings.
- `Sources/GlanceTranslate/Resources/ServicesMenu.xcstrings` holds the right-click Services menu title.
- The English text is the key. A missing string shows in English.
- Xcode compiles the catalogs into the `.lproj` folders when you build.

## Fix or add a language

1. Open `Localizable.xcstrings` in Xcode. Pick a language in the list, or press `+` to add one.
2. Keep placeholders such as `%@`, `%lld` and `%1$@` exactly as they are.
3. Run `./build.sh build` and open the app with `-AppleLanguages "(<code>)"` to see it.

New strings in code are picked up by Xcode (Product → Export Localizations, or open the catalog).

## Not translated

- Language names in the pickers (shown in English).
- The AI prompts sent to the model.
- Technical errors from AI providers.

## Planned

Bulgarian, Danish, Norwegian, Finnish, Slovak, Croatian, Serbian, Slovenian, Estonian, Latvian, Lithuanian, Catalan, Malay, Filipino, Bengali, Tamil, Telugu, Marathi, Gujarati, Kannada, Malayalam, Punjabi, Persian, Urdu, Uzbek, Azerbaijani, Kyrgyz, Tajik.
