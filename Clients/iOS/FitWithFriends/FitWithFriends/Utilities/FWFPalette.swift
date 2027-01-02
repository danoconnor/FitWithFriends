//
//  FWFPalette.swift
//  FitWithFriends
//
//  Colors that are the same in light and dark mode, shared by the phone and the watch.
//  Colors that change with the mode (Bg, Surface, Ink, Brand…) live in Colors.xcassets.
//

import SwiftUI

extension Color {
    /// A color from a hex number, like 0x3C5BBF
    init(rgb: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((rgb >> 16) & 0xFF) / 255,
                  green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255,
                  opacity: opacity)
    }
}

enum FWFPalette {
    /// The user: their face, their bars in a chart.
    static let you = Color(rgb: 0x3C5BBF)
    static let deepBlue = Color(rgb: 0x2A3F7A)

    /// Behind a race that's still going.
    static let raceGradient = LinearGradient(colors: [deepBlue, you], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Behind results.
    static let resultGradient = LinearGradient(colors: [you, deepBlue], startPoint: .top, endPoint: .bottom)

    static let gold = Color(rgb: 0xE3B04B)
    static let silver = Color(rgb: 0xC9CED6)
    static let bronze = Color(rgb: 0xCE8F60)
    /// For text on a medal, which is pale in both modes.
    static let medalInk = Color(rgb: 0x16181D)

    static func medal(for place: Int) -> Color? {
        switch place {
        case 1: return gold
        case 2: return silver
        case 3: return bronze
        default: return nil
        }
    }

    // Only for the activity rings themselves
    static let moveRing = Color(rgb: 0xFA114F)
    static let exerciseRing = Color(rgb: 0x92E82A)
    static let standRing = Color(rgb: 0x1EEAEF)

    /// Friends' colors. White initials are readable on all of them, and none looks like a ring or a medal.
    /// There are `FriendColors.count` of them.
    private static let friends: [Color] = [0x7B3F73, 0x2B6B4E, 0xA04A2C, 0x566079, 0x1D6B74, 0x7D5A12, 0x94364C, 0x4F6B2A]
        .map { Color(rgb: $0) }

    static func friend(_ index: Int) -> Color { friends[index % friends.count] }
}
