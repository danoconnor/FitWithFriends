//
//  UpdateRequiredView.swift
//  FitWithFriends
//
//  Shown instead of the app when the server no longer supports this version.
//

import SwiftUI

struct UpdateRequiredView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                AppMark(size: 84)
                    .padding(.bottom, 20)
                Text(AttributedString(localized: "Time to **update.**", emphasis: Color("Brand")))
                    .fwfFont(.display)
                    .foregroundStyle(Color("Ink"))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("updateRequiredScreen")
                Text("This version can't read the latest scores. Your competitions are safe.")
                    .fwfFont(.body)
                    .foregroundStyle(Color("InkSoft"))
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 36)
            .padding(.top, 110)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color("Bg").ignoresSafeArea())
        .fwfFooter {
            FWFButton("Update in the App Store") { openURL(AppStoreLink.url) }
        }
    }
}

#Preview {
    UpdateRequiredView()
}
