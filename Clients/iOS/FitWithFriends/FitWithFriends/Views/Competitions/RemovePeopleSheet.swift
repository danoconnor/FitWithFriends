//
//  RemovePeopleSheet.swift
//  FitWithFriends
//
//  Where the person who started a competition can take somebody out of it.
//

import SwiftUI

struct RemovePeopleSheet: View {
    @ObservedObject var viewModel: CompetitionDetailViewModel

    @Environment(\.dismiss) private var dismiss
    /// Who the alert asks about.
    @State private var personToRemove: Racer?

    var body: some View {
        FWFTaskSheet(title: "Remove someone", onClose: { dismiss() }) {
            Text("Only you can do this, because you started the competition.")
                .fwfFont(.body)
                .foregroundStyle(Color("InkSoft"))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("removePeopleScreen")

            FWFGroup(dividerInset: 70) {
                ForEach(viewModel.removablePeople) { racer in
                    FWFRow(racer.fullName, subtitle: viewModel.scoreText(for: racer)) {
                        FriendFace(racer, size: 36)
                    } trailing: {
                        removeButton(racer)
                    }
                }
            }
        }
        // The name is gone before the alert is
        .alert(personToRemove.map { "Remove \($0.shortName)?" } ?? "Remove someone",
               isPresented: Binding(get: { personToRemove != nil }, set: { if !$0 { personToRemove = nil } }),
               presenting: personToRemove) { racer in
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                Task { await viewModel.remove(racer) }
            }
        } message: { _ in
            Text(viewModel.removalWarning)
        }
        // On its own view, since a view can only show one alert
        .background {
            Color.clear.alert("That didn't work",
                              isPresented: Binding(get: { viewModel.removalErrorMessage != nil },
                                                   set: { if !$0 { viewModel.removalErrorMessage = nil } })) {
                Button("OK") {}
            } message: {
                Text(viewModel.removalErrorMessage ?? "")
            }
        }
        .interactiveDismissDisabled(viewModel.removingUserId != nil)
        .onChange(of: viewModel.removablePeople.isEmpty) { _, isEmpty in
            if isEmpty { dismiss() }
        }
    }

    private func removeButton(_ racer: Racer) -> some View {
        let isRemoving = viewModel.removingUserId == racer.userId
        return Button { personToRemove = racer } label: {
            Text("Remove")
                .fwfFont(.detail, weight: .semibold)
                .foregroundStyle(Color("Hot"))
                .opacity(isRemoving ? 0 : 1)
                .overlay { if isRemoving { ProgressView().tint(Color("Hot")) } }
                .padding(.horizontal, 15)
                .padding(.vertical, 6)
                .frame(minHeight: 36)
                .background(Capsule().fill(Color("HotSoft")))
                .fixedSize()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(FWFPressableStyle())
        .disabled(viewModel.removingUserId != nil)
        .accessibilityLabel(isRemoving ? "Removing \(racer.fullName)" : "Remove \(racer.fullName)")
        .accessibilityIdentifier("removePersonButton")
    }
}
