import Foundation

struct Language: Identifiable, Hashable, Sendable {
    let name: String
    let native: String
    let flag: String
    var id: String { name }
}

let languages: [Language] = [
    Language(name: "English", native: "English", flag: "🇬🇧"),
    Language(name: "Spanish", native: "Español", flag: "🇪🇸"),
    Language(name: "French", native: "Français", flag: "🇫🇷"),
    Language(name: "German", native: "Deutsch", flag: "🇩🇪"),
    Language(name: "Italian", native: "Italiano", flag: "🇮🇹"),
    Language(name: "Portuguese", native: "Português", flag: "🇵🇹"),
    Language(name: "Dutch", native: "Nederlands", flag: "🇳🇱"),
    Language(name: "Polish", native: "Polski", flag: "🇵🇱"),
    Language(name: "Czech", native: "Čeština", flag: "🇨🇿"),
    Language(name: "Swedish", native: "Svenska", flag: "🇸🇪"),
    Language(name: "Greek", native: "Ελληνικά", flag: "🇬🇷"),
    Language(name: "Russian", native: "Русский", flag: "🇷🇺"),
    Language(name: "Ukrainian", native: "Українська", flag: "🇺🇦"),
    Language(name: "Uzbek", native: "Oʻzbekcha", flag: "🇺🇿"),
    Language(name: "Kazakh", native: "Қазақша", flag: "🇰🇿"),
    Language(name: "Kyrgyz", native: "Кыргызча", flag: "🇰🇬"),
    Language(name: "Tajik", native: "Тоҷикӣ", flag: "🇹🇯"),
    Language(name: "Azerbaijani", native: "Azərbaycanca", flag: "🇦🇿"),
    Language(name: "Turkish", native: "Türkçe", flag: "🇹🇷"),
    Language(name: "Arabic", native: "العربية", flag: "🇸🇦"),
    Language(name: "Hebrew", native: "עברית", flag: "🇮🇱"),
    Language(name: "Persian", native: "فارسی", flag: "🇮🇷"),
    Language(name: "Hindi", native: "हिन्दी", flag: "🇮🇳"),
    Language(name: "Bengali", native: "বাংলা", flag: "🇧🇩"),
    Language(name: "Urdu", native: "اردو", flag: "🇵🇰"),
    Language(name: "Chinese (Simplified)", native: "简体中文", flag: "🇨🇳"),
    Language(name: "Chinese (Traditional)", native: "繁體中文", flag: "🇹🇼"),
    Language(name: "Japanese", native: "日本語", flag: "🇯🇵"),
    Language(name: "Korean", native: "한국어", flag: "🇰🇷"),
    Language(name: "Indonesian", native: "Bahasa Indonesia", flag: "🇮🇩"),
    Language(name: "Malay", native: "Bahasa Melayu", flag: "🇲🇾"),
    Language(name: "Vietnamese", native: "Tiếng Việt", flag: "🇻🇳"),
    Language(name: "Thai", native: "ไทย", flag: "🇹🇭"),
    Language(name: "Filipino", native: "Filipino", flag: "🇵🇭"),
]

let allLanguages = languages.map(\.name)

func flag(for language: String) -> String {
    languages.first { $0.name == language }?.flag ?? "🌐"
}
