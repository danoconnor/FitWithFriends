//
//  LocalizationTests.swift
//  FitWithFriends
//

@testable import Fit_with_Friends
import XCTest

final class LocalizationTests: XCTestCase {
    private static let languages: Set = ["es", "pt", "de", "ja", "fr", "ko", "id", "tr", "it", "zh-Hant"]

    /// The texts that the server's notifications name, with what it fills in: the competition's
    /// name, or the place and the points. Renaming one brings back the English notification.
    private static let notificationPlaceholders = [
        "notification.ended.title": ["1@"],
        "notification.processing.body": [],
        "notification.results.body": ["1@"],
        "notification.results.points.body": ["1@", "2@"]
    ]

    /// English takes the place in words, "third" or "21st", which the server sends last.
    private static let englishPlacePlaceholders = [
        "notification.results.body": ["2@"],
        "notification.results.points.body": ["2@", "3@"]
    ]

    private struct Catalog: Decodable {
        struct Entry: Decodable {
            let shouldTranslate: Bool?
            let localizations: [String: Localization]?
        }

        struct Localization: Decodable {
            struct Unit: Decodable { let value: String }
            struct Wrapper: Decodable { let stringUnit: Unit }
            struct Variations: Decodable { let plural: [String: Wrapper] }

            let stringUnit: Unit?
            let variations: Variations?

            /// Every wording of the text, by the kind of number it's for.
            var texts: [String: String] {
                if let stringUnit { return ["other": stringUnit.value] }
                return variations?.plural.mapValues(\.stringUnit.value) ?? [:]
            }
        }

        let strings: [String: Entry]
    }

    private func catalog(_ name: String) throws -> Catalog {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../FitWithFriends/\(name).xcstrings")
        return try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: file))
    }

    /// "%2$@ and %1$lld" gives ["1lld", "2@"].
    private func placeholders(_ text: String) -> [String] {
        text.replacing("%%", with: "").matches(of: /%(?:(\d+)\$)?(@|lld)/).enumerated()
            .map { index, match in "\(match.1.map(String.init) ?? "\(index + 1)")\(match.2)" }
            .sorted()
    }

    func test_everyTextIsInEveryLanguage() throws {
        for name in ["Localizable", "InfoPlist"] {
            for (key, entry) in try catalog(name).strings where entry.shouldTranslate != false {
                let translated = Set((entry.localizations ?? [:]).filter { !$0.value.texts.isEmpty }.keys)
                XCTAssertEqual(Self.languages.subtracting(translated), [], "\"\(key)\" in \(name) has no translation")
            }
        }
    }

    /// A translation with other placeholders than the code fills in would show the wrong value or crash.
    func test_translationsKeepThePlaceholders() throws {
        for (key, entry) in try catalog("Localizable").strings {
            for (language, localization) in entry.localizations ?? [:] {
                var expected = Self.notificationPlaceholders[key] ?? placeholders(key)
                if language == "en", let english = Self.englishPlacePlaceholders[key] { expected = english }
                let text = try XCTUnwrap(localization.texts["other"], "\"\(key)\" in \(language) has no text for other numbers")
                XCTAssertEqual(placeholders(text), expected, "\"\(key)\" in \(language)")
            }
        }
    }

    /// The compiler fills in a missing text with its key, which a phone would then show.
    func test_notificationsHaveTheirTexts() throws {
        for language in Self.languages.union(["en"]) {
            let strings = try XCTUnwrap(Bundle(path: XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))))
            for key in Self.notificationPlaceholders.keys {
                XCTAssertNotEqual(strings.localizedString(forKey: key, value: nil, table: nil), key, language)
            }
        }
    }

    func test_appComesWithEveryLanguage() {
        XCTAssertEqual(Set(Bundle.main.localizations).subtracting(["Base", "en"]), Self.languages)
    }

    // MARK: - What the phone puts together

    private func text(_ resource: LocalizedStringResource, in language: String) -> String {
        var resource = resource
        resource.locale = Locale(identifier: language)
        return String(localized: resource)
    }

    func test_pluralsFollowTheNumber() {
        XCTAssertEqual(text("\(1) days left", in: "en"), "1 day left")
        XCTAssertEqual(text("\(4) days left", in: "en"), "4 days left")
        XCTAssertEqual(text("\(1) days left", in: "es"), "Queda 1 día")
        XCTAssertEqual(text("\(4) days left", in: "es"), "Quedan 4 días")
        XCTAssertEqual(text("\(4) days left", in: "ja"), "残り4日")
    }

    func test_pluralsFollowTheNumberBesideOtherValues() {
        let name = "Step Showdown"
        XCTAssertEqual(text("I logged \(1) days in \(name) on Fit with Friends and never quit. 💪", in: "en"),
                       "I logged 1 day in Step Showdown on Fit with Friends and never quit. 💪")
        XCTAssertEqual(text("I logged \(7) days in \(name) on Fit with Friends and never quit. 💪", in: "de"),
                       "Ich war bei Step Showdown in Fit with Friends 7 Tage dabei und habe nicht aufgegeben. 💪")
    }

    func test_valuesCanChangeOrder() {
        XCTAssertEqual(text("\("390") behind \("Alice")", in: "fr"), "390 derrière Alice")
        XCTAssertEqual(text("\("390") behind \("Alice")", in: "ja"), "Aliceまであと390")
        XCTAssertEqual(text("\("4位") of \(5)", in: "ja"), "5人中4位")
    }

    func test_percentSignsSurvive() {
        XCTAssertEqual(text("1 point a percent, up to \("600") a day", in: "pt"), "1 ponto por 1%, até 600 por dia")
        XCTAssertEqual(text("A point a percent,", in: "ja"), "1%で1ポイント、")
    }
}
