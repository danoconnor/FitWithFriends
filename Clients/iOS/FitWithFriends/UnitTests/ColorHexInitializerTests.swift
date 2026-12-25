//
//  ColorHexInitializerTests.swift
//  FitWithFriends
//
//  Covers the `Color(hex:)` initializer added to support the design-system
//  palette (used by FWFAvatar's deterministic color list and the activity
//  strip cards).
//

import SwiftUI
import XCTest
@testable import Fit_with_Friends

final class ColorHexInitializerTests: XCTestCase {

    func test_hex_acceptsSixCharString() {
        // Sanity check: equivalent to red via direct RGB.
        let fromHex = Color(hex: "FF0000")
        let fromRGB = Color(.sRGB, red: 1.0, green: 0.0, blue: 0.0, opacity: 1.0)
        XCTAssertEqual(fromHex.description, fromRGB.description)
    }

    func test_hex_acceptsHashPrefix() {
        XCTAssertEqual(Color(hex: "#16181D").description, Color(hex: "16181D").description)
    }

    func test_hex_isCaseInsensitive() {
        XCTAssertEqual(Color(hex: "fa114f").description, Color(hex: "FA114F").description)
    }

    func test_hex_acceptsEightCharStringWithAlpha() {
        // 80 alpha = 128/255 ≈ 0.5
        let translucent = Color(hex: "80FF0000")
        let expected = Color(.sRGB, red: 1.0, green: 0.0, blue: 0.0, opacity: 128.0 / 255.0)
        XCTAssertEqual(translucent.description, expected.description)
    }

    func test_hex_invalidStringYieldsBlackOpaque() {
        // Out-of-spec strings should produce a deterministic fallback (black) rather than crashing.
        let black = Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 1.0)
        XCTAssertEqual(Color(hex: "ZZ").description, black.description)
    }
}

/// Brand colors used behind white text or icons (`BrandDeep`, `BrandDeepHi`, `BrandFill`).
/// `Brand` and `BrandHi` turn pale in dark mode, which washes white text out.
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
        for name in ["BrandDeep", "BrandDeepHi", "BrandFill"] {
            for style in [UIUserInterfaceStyle.light, .dark] {
                let contrast = contrastWithWhite(try resolved(name, style))
                XCTAssertGreaterThanOrEqual(contrast, 4.5, "\(name) in \(style == .dark ? "dark" : "light") mode")
            }
        }
    }

    func test_lightModeMatchesBrandColors() throws {
        for (fill, brand) in [("BrandDeep", "Brand"), ("BrandDeepHi", "BrandHi"), ("BrandFill", "Brand")] {
            XCTAssertEqual(components(try resolved(fill, .light)), components(try resolved(brand, .light)),
                           "\(fill) must look like \(brand) in light mode")
        }
    }
}
