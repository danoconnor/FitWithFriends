//
//  FriendFace.swift
//  FitWithFriends
//
//  Someone's initials in a circle. Shared by the phone and the watch.
//

import SwiftUI

struct FriendFace: View {
    enum Backdrop {
        /// A white card or the page.
        case plain
        /// The blue race card, where the user's own face is white so it stands out.
        case blue
    }

    let userId: String
    /// The color this person has among the others on the screen. Nil uses the one from their user ID.
    let colorIndex: Int?
    let initials: String
    let isYou: Bool
    var size: CGFloat = 36
    var backdrop: Backdrop = .plain
    /// A medal ring around the face.
    var ring: Color?

    init(userId: String, colorIndex: Int? = nil, initials: String, isYou: Bool, size: CGFloat = 36, backdrop: Backdrop = .plain, ring: Color? = nil) {
        self.userId = userId
        self.colorIndex = colorIndex
        self.initials = initials
        self.isYou = isYou
        self.size = size
        self.backdrop = backdrop
        self.ring = ring
    }

    init(_ racer: Racer, size: CGFloat = 36, backdrop: Backdrop = .plain, ring: Color? = nil) {
        self.init(userId: racer.userId, colorIndex: racer.colorIndex, initials: racer.initials, isYou: racer.isYou, size: size, backdrop: backdrop, ring: ring)
    }

    private var isWhite: Bool { isYou && backdrop == .blue }

    private var fill: Color {
        if isWhite { return .white }
        return isYou ? FWFPalette.you : FWFPalette.friend(colorIndex ?? FriendColors.preferredIndex(userId: userId))
    }

    var body: some View {
        Text(initials)
            // Sized to the circle, so it doesn't follow the text size setting
            .font(.system(size: size * 0.37, weight: isYou ? .bold : .semibold))
            .foregroundStyle(isWhite ? FWFPalette.deepBlue : .white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, size * 0.08)
            .frame(width: size, height: size)
            .background(Circle().fill(fill))
            .overlay {
                if let ring {
                    Circle().strokeBorder(ring, lineWidth: max(2, size * 0.055)).padding(-max(2, size * 0.055))
                } else if backdrop == .blue, !isYou {
                    Circle().strokeBorder(.white.opacity(0.92), lineWidth: 2).padding(-2)
                }
            }
            .accessibilityHidden(true)
    }
}

/// An open place on the line before a competition starts.
struct OpenPlace: View {
    var size: CGFloat = 34
    var backdrop: FriendFace.Backdrop = .blue

    private var color: Color { backdrop == .blue ? .white : Color.secondary }

    var body: some View {
        Image(systemName: "plus")
            .font(.system(size: size * 0.36, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background {
                Circle().fill(backdrop == .blue ? Color(rgb: 0x3350A6) : Color.clear)
                Circle().strokeBorder(color, style: StrokeStyle(lineWidth: 1.6, dash: [4, 3.6]))
            }
            .accessibilityHidden(true)
    }
}
