//
//  ConfettiPattern.swift
//  FitWithFriends
//
//  Confetti that doesn't move: for the shared picture, and for people who turned on Reduce Motion.
//

import SwiftUI

struct ConfettiPattern: View {
    private struct Piece {
        let x: CGFloat
        let y: CGFloat
        let color: Color
        let angle: Double
        var isRound = false
    }

    /// Leaves the middle free, for text that's centered.
    var keepsCenterFree = false

    /// Drawn for a 340 point wide picture.
    private static let width: CGFloat = 340
    private static let lavender = Color(rgb: 0xA5B6FF)
    private static let pieces: [Piece] = [
        Piece(x: 284, y: 10, color: .white, angle: -50),
        Piece(x: 317, y: 10, color: FWFPalette.standRing, angle: 25),
        Piece(x: 277, y: 28, color: FWFPalette.moveRing, angle: 0, isRound: true),
        Piece(x: 268, y: 59, color: FWFPalette.gold, angle: 0, isRound: true),
        Piece(x: 311, y: 68, color: FWFPalette.exerciseRing, angle: 95),
        Piece(x: 326, y: 98, color: .white, angle: 5),
        Piece(x: 301, y: 102, color: .white, angle: 35),
        Piece(x: 267, y: 110, color: FWFPalette.gold, angle: 0, isRound: true),
        Piece(x: 303, y: 131, color: lavender, angle: 85),
        Piece(x: 331, y: 139, color: FWFPalette.exerciseRing, angle: 105),
        Piece(x: 322, y: 152, color: FWFPalette.standRing, angle: 50),
        Piece(x: 277, y: 150, color: FWFPalette.standRing, angle: 25),
        Piece(x: 301, y: 163, color: FWFPalette.moveRing, angle: 0, isRound: true),
        Piece(x: 328, y: 180, color: FWFPalette.exerciseRing, angle: 55),
        Piece(x: 24, y: 158, color: FWFPalette.gold, angle: 0, isRound: true),
        Piece(x: 60, y: 167, color: FWFPalette.moveRing, angle: 0, isRound: true),
        Piece(x: 101, y: 155, color: lavender, angle: 55),
        Piece(x: 150, y: 157, color: FWFPalette.exerciseRing, angle: 75),
        Piece(x: 190, y: 168, color: FWFPalette.moveRing, angle: 0, isRound: true),
        Piece(x: 222, y: 160, color: FWFPalette.standRing, angle: 25),
        Piece(x: 4, y: 198, color: .white, angle: 60),
        Piece(x: 328, y: 237, color: lavender, angle: -40),
        Piece(x: 329, y: 284, color: FWFPalette.gold, angle: 0, isRound: true),
    ]

    var body: some View {
        Canvas { context, size in
            let scale = size.width / Self.width
            for piece in Self.pieces where !keepsCenterFree || piece.x > 265 {
                draw(piece, at: CGPoint(x: piece.x * scale, y: piece.y), in: context)
                if keepsCenterFree {
                    draw(piece, at: CGPoint(x: (Self.width - piece.x) * scale, y: piece.y + 14), in: context)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ piece: Piece, at point: CGPoint, in context: GraphicsContext) {
        var context = context
        context.translateBy(x: point.x, y: point.y)
        context.rotate(by: .degrees(piece.angle))
        let path = piece.isRound
            ? Path(ellipseIn: CGRect(x: -4, y: -4, width: 8, height: 8))
            : Path(roundedRect: CGRect(x: -6, y: -3, width: 12, height: 6), cornerRadius: 1.5)
        context.fill(path, with: .color(piece.color))
    }
}
