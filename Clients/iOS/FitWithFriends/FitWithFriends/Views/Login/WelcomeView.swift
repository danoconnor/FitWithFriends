//
//  WelcomeView.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 11/20/20.
//

import SwiftUI

struct WelcomeView: View {
    private let objectGraph: IObjectGraph
    @StateObject private var viewModel: WelcomeViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(objectGraph: IObjectGraph) {
        self.objectGraph = objectGraph
        _viewModel = StateObject(wrappedValue: WelcomeViewModel(authenticationManager: objectGraph.authenticationManager))
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        AppMark(size: 34)
                        Text(verbatim: "Fit with Friends")
                            .fwfFont(.body, weight: .semibold)
                            .foregroundStyle(Color("Ink"))
                    }
                    .padding(.top, 12)

                    Spacer(minLength: 32)
                    FWFHeadline(first: "Close rings.", second: "Beat your friends.", style: .hero)
                        .minimumScaleFactor(0.7)
                        .accessibilityIdentifier("welcomeScreen")
                    Text("Friendly competitions, scored by the activity your iPhone and Apple Watch already count.")
                        .fwfFont(.body)
                        .foregroundStyle(Color("InkSoft"))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14)
                    if !dynamicTypeSize.isAccessibilitySize {
                        SampleRaceCard().padding(.top, 36)
                    }
                    Spacer(minLength: 32)
                }
                .padding(.horizontal, FWFMetrics.pageMargin)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color("Bg").ignoresSafeArea())
        .fwfFooter { signInButtons }
        .animation(.default, value: viewModel.loginState.isFailed)
        .sheet(isPresented: Binding(get: { viewModel.asksForName }, set: { if !$0 { viewModel.cancelNameEntry() } })) {
            UserNameInputView { firstName, lastName in
                viewModel.createUserAndLogin(firstName: firstName, lastName: lastName)
            }
        }
    }

    @ViewBuilder
    private var signInButtons: some View {
        if viewModel.loginState.isFailed {
            FWFNotice(title: .verbatim(viewModel.loginState.errorMessage))
                .accessibilityIdentifier("signInError")
        }
        if viewModel.loginState == .inProgress {
            ProgressView()
                .controlSize(.large)
                .frame(height: 52)
                .accessibilityLabel("Signing in")
                .accessibilityIdentifier("loginProgressSpinner")
        } else {
            Button { viewModel.login() } label: {
                Label("Sign in with Apple", systemImage: "applelogo")
                    .fwfFont(.body, weight: .semibold)
                    // Black in light mode and white in dark mode, as Apple asks
                    .foregroundStyle(Color("Bg"))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(Color("Ink")))
            }
            .buttonStyle(FWFPressableStyle())
            .accessibilityIdentifier("signInButton")
        }
        // With very large text the room goes to what the app is for
        if !dynamicTypeSize.isAccessibilitySize {
            Text("Free to use. Works best with an Apple Watch.")
                .fwfFont(.caption)
                .foregroundStyle(Color("InkSoft"))
                .multilineTextAlignment(.center)
        }
    }
}

/// The app's mark: a runner on blue.
struct AppMark: View {
    var size: CGFloat

    var body: some View {
        Image(systemName: "figure.run")
            .font(.system(size: size * 0.52, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(FWFPalette.raceGradient))
            .accessibilityHidden(true)
    }
}

/// What a competition looks like, for someone who hasn't seen one.
private struct SampleRaceCard: View {
    private let standings = Standings(
        results: [("sample-sarah", "Sarah", "Kim", 318.0), ("sample-marcus", "Marcus", "Johnson", 362),
                  ("you", "Jordan", "Taylor", 422), ("sample-alice", "Alice", "Chen", 480)]
            .map { UserCompetitionPoints(userId: $0.0, firstName: $0.1, lastName: $0.2, total: $0.3) },
        currentUserId: "you",
        unit: .points)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text("Friends Challenge").fwfFont(.name)
                Spacer(minLength: 8)
                Text("\(4) days left").fwfFont(.detail)
            }
            RaceLineView(line: RaceLine(standings: standings))
        }
        .padding(20)
        .fwfBlueCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("An example: Friends Challenge, 4 days left. You're 2nd of 4, 58 behind Alice.")
    }
}

#Preview {
    WelcomeView(objectGraph: MockObjectGraph())
}
