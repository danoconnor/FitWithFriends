//
//  AppLanguage.swift
//  FitWithFriends
//
//  Helpers for the app's text. The translations are in Localizable.xcstrings, which the phone and the
//  watch share.
//

import Foundation

/// The language the app is showing. It's English on a phone set to a language the app isn't translated to.
enum AppLanguage {
    /// "en", "es", "zh-Hant"
    static let code = Bundle.main.preferredLocalizations.first ?? "en"

    static var isEnglish: Bool { code.hasPrefix("en") }
}

extension String {
    /// The same words later in a line: "145 behind Marcus · gap grew 24 today". Only English gets a small
    /// first letter, since in other languages the first word can be a name or a German noun.
    var inMidSentence: String {
        AppLanguage.isEnglish ? prefix(1).lowercased() + dropFirst() : self
    }

    /// Dates on their own. Languages like French and Spanish write days and months with a small first letter,
    /// which looks wrong under "Hier".
    var startingWithCapital: String { prefix(1).uppercased(with: .current) + dropFirst() }
}

extension LocalizedStringResource {
    /// Text that isn't the app's own, such as a competition's name, where the app's own text usually goes.
    static func verbatim(_ text: String) -> LocalizedStringResource { "\(text)" }
}
