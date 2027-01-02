//
//  CompetitionShareCardView.swift
//  FitWithFriends
//
//  The picture that goes out when someone shares a result.
//

import SwiftUI

struct CompetitionShareCardView: View {
    static let size = CGSize(width: 340, height: 460)

    let result: CompetitionResult

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(result.competition.competitionName)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .lineLimit(2)
                Text(result.shareHeadline)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(result.shareSubline)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(2)
                Spacer(minLength: 12)
                PodiumView(entries: result.podiumEntries,
                           size: PodiumView.Size(steps: [112, 82, 58], faces: [66, 54, 54]),
                           name: result.shareName)
            }
            .padding(.horizontal, 24)
            .padding(.top, 26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background {
                LinearGradient(colors: [FWFPalette.you, Color(rgb: 0x22346B)], startPoint: .top, endPoint: .bottom)
                    .overlay { if result.won { ConfettiPattern() } }
            }

            HStack(spacing: 10) {
                AppMark(size: 30)
                Text(verbatim: "Fit with Friends")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(FWFPalette.medalInk)
                Spacer(minLength: 8)
                Text(result.competition.days.rangeText)
                    .font(.system(size: 13))
                    .foregroundStyle(Color(rgb: 0x4B5160))
            }
            .lineLimit(1)
            .padding(.horizontal, 20)
            .frame(height: 56)
            .background(.white)
        }
        .foregroundStyle(.white)
        .frame(width: Self.size.width, height: Self.size.height)
    }
}

extension CompetitionResult {
    /// What Share offers for an ended competition: the picture, a sentence and the App Store link.
    /// Never an invite, since nobody can compete in it any more.
    @MainActor
    func shareContent(displayScale: CGFloat) -> ShareContent {
        var items: [Any] = []
        if let image = sharePicture(displayScale: displayScale) { items.append(image) }
        items.append(shareText)
        items.append(AppStoreLink.url)
        return ShareContent(items: items)
    }

    /// The picture looks the same whatever the phone's text size and appearance are.
    @MainActor
    func sharePicture(displayScale: CGFloat) -> UIImage? {
        let renderer = ImageRenderer(content: CompetitionShareCardView(result: self)
            .environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, .large))
        renderer.scale = max(displayScale, 3)
        return renderer.uiImage
    }
}
