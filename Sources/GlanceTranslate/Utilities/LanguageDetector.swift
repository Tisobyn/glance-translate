import NaturalLanguage

/// Finds the language of a text on the Mac, so we do not depend on the AI guessing it.
/// Small on-device models often get this wrong (for example Russian vs Ukrainian, or short texts).
enum LanguageDetector {
    /// Our language names (see `languages`) by Apple's language code.
    private static let codes: [NLLanguage: String] = [
        .english: "English", .spanish: "Spanish", .french: "French", .german: "German",
        .italian: "Italian", .portuguese: "Portuguese", .dutch: "Dutch", .polish: "Polish",
        .czech: "Czech", .swedish: "Swedish", .greek: "Greek", .russian: "Russian",
        .ukrainian: "Ukrainian", .init("uz"): "Uzbek", .init("kk"): "Kazakh",
        .init("ky"): "Kyrgyz", .init("tg"): "Tajik", .init("az"): "Azerbaijani",
        .turkish: "Turkish", .arabic: "Arabic", .hebrew: "Hebrew", .persian: "Persian",
        .hindi: "Hindi", .bengali: "Bengali", .urdu: "Urdu",
        .simplifiedChinese: "Chinese (Simplified)", .traditionalChinese: "Chinese (Traditional)",
        .japanese: "Japanese", .korean: "Korean", .indonesian: "Indonesian", .malay: "Malay",
        .vietnamese: "Vietnamese", .thai: "Thai", .init("fil"): "Filipino", .init("tl"): "Filipino",
    ]

    /// Below this confidence we say "unknown" and let the AI decide.
    private static let minConfidence = 0.65

    /// The language of `text` as one of our language names, or nil when we are not sure.
    static func detect(_ text: String) -> String? {
        let sample = String(text.prefix(1000))
        // Need some real letters. Numbers, links and symbols tell us nothing.
        guard sample.unicodeScalars.filter({ CharacterSet.letters.contains($0) }).count >= 3 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = Array(codes.keys)
        recognizer.processString(sample)
        guard let (language, confidence) = recognizer.languageHypotheses(withMaximum: 1).first,
              confidence >= minConfidence else { return nil }
        return codes[language]
    }
}
