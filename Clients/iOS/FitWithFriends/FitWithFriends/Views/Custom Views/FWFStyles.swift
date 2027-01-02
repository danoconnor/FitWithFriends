//
//  FWFStyles.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 3/26/26.
//
//  Text sizes that follow the user's setting. The rest of the design system is in
//  FWFComponents.swift and FWFPalette.swift.
//

import SwiftUI

// MARK: - Scaled Font

/// A system font at an exact design size that still follows the user's text size setting
/// (a plain `.system(size:)` font ignores it).
struct FWFScaledFontModifier: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    init(size: CGFloat, weight: Font.Weight, design: Font.Design, relativeTo textStyle: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: textStyle)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }
}

extension View {
    func fwfScaledFont(size: CGFloat,
                       weight: Font.Weight = .regular,
                       design: Font.Design = .default,
                       relativeTo textStyle: Font.TextStyle = .body) -> some View {
        modifier(FWFScaledFontModifier(size: size, weight: weight, design: design, relativeTo: textStyle))
    }
}
