import Foundation

private let isItalian = Locale.preferredLanguages.first?.hasPrefix("it") ?? false

/// Picks the Italian or English text according to the system language.
func L(_ english: String, _ italian: String) -> String {
    isItalian ? italian : english
}
