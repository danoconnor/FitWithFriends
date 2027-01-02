//
//  BrandColorTests.swift
//  FitWithFriends
//

import SwiftUI
import XCTest
@testable import Fit_with_Friends

/// Colors behind white text or icons. `Brand` turns pale in dark mode, which would wash white
/// text out, so it isn't one of them.
final class BrandFillColorTests: XCTestCase {
    private func resolved(_ name: String, _ style: UIUserInterfaceStyle) throws -> UIColor {
        let traits = UITraitCollection(userInterfaceStyle: style)
        let color = try XCTUnwrap(UIColor(named: name, in: .main, compatibleWith: traits), "Missing color \(name)")
        return color.resolvedColor(with: traits)
    }

    private func components(_ color: UIColor) -> [CGFloat] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }

    /// WCAG contrast ratio between white and `color`.
    private func contrastWithWhite(_ color: UIColor) -> CGFloat {
        func linear(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let rgb = components(color)
        let luminance = 0.2126 * linear(rgb[0]) + 0.7152 * linear(rgb[1]) + 0.0722 * linear(rgb[2])
        return 1.05 / (luminance + 0.05)
    }

    func test_whiteTextIsReadable_inLightAndDarkMode() throws {
        for name in ["BrandFill"] {
            for style in [UIUserInterfaceStyle.light, .dark] {
                let contrast = contrastWithWhite(try resolved(name, style))
                XCTAssertGreaterThanOrEqual(contrast, 4.5, "\(name) in \(style == .dark ? "dark" : "light") mode")
            }
        }
    }

    /// The blue cards are the same in light and dark mode, and all their text is white.
    func test_whiteTextIsReadable_onTheBlueCards() {
        for color in [FWFPalette.deepBlue, FWFPalette.you] {
            XCTAssertGreaterThanOrEqual(contrastWithWhite(UIColor(color)), 4.5)
        }
    }

    /// Buttons keep their color at night. Blue text doesn't, because it has to stand out on black.
    func test_buttonsLookTheSameInLightAndDarkMode() throws {
        XCTAssertEqual(components(try resolved("BrandFill", .light)), components(try resolved("BrandFill", .dark)))
        XCTAssertNotEqual(components(try resolved("Brand", .light)), components(try resolved("Brand", .dark)))
    }
}
