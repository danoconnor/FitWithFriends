//
//  WatchStyle.swift
//  FitWithFriends Watch App
//
//  Text sizes and backgrounds of the watch app.
//

import SwiftUI

extension View {
    /// A size in points that follows the text size setting.
    func watchFont(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(WatchFont(size: size, weight: weight, design: design))
    }

    /// The title beside the back button. It would otherwise be in the accent color, which is too dark on black.
    func watchTitle(_ title: String) -> some View {
        #if os(watchOS)
        navigationTitle { Text(title).foregroundStyle(.white) }
        #else
        navigationTitle(title)
        #endif
    }

    /// Fills the screen behind a page of the pager, or a screen of its own.
    func watchBackground(_ gradient: LinearGradient, isPage: Bool = false) -> some View {
        modifier(WatchBackground(gradient: gradient, isPage: isPage))
    }
}

private struct WatchFont: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    func body(content: Content) -> some View {
        content.font(.system(size: size * scale, weight: weight, design: design))
    }
}

private struct WatchBackground: ViewModifier {
    let gradient: LinearGradient
    let isPage: Bool

    func body(content: Content) -> some View {
        #if os(watchOS)
        if isPage {
            content.containerBackground(gradient, for: .tabView)
        } else {
            content.containerBackground(gradient, for: .navigation)
        }
        #else
        content.background(gradient.ignoresSafeArea())
        #endif
    }
}

enum WatchPalette {
    private static let blue = FWFPalette.you
    private static let navy = Color(rgb: 0x22346B)
    private static let night = Color(rgb: 0x0B1125)

    /// Behind a race. It gets dark at the bottom, where the small text is.
    static let race = LinearGradient(stops: [.init(color: blue, location: 0), .init(color: navy, location: 0.62), .init(color: night, location: 1)],
                                     startPoint: .top, endPoint: .bottom)
    static let result = FWFPalette.resultGradient
    /// Behind a screen without a race.
    static let quiet = LinearGradient(stops: [.init(color: navy, location: 0), .init(color: night, location: 0.7)], startPoint: .top, endPoint: .bottom)

    static let row = Color(rgb: 0x1C1E24)
    static let secondaryText = Color(rgb: 0xC9CDD8)
    /// Something isn't up to date.
    static let warning = Color(rgb: 0xFFC2CE)
}
