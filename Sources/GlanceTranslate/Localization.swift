import Foundation

/// The text in the user's language. The English text is the key, and it is also the fallback.
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Same, with values filled in (%@ for text, %lld for whole numbers).
func Lf(_ key: String, _ args: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), arguments: args)
}
