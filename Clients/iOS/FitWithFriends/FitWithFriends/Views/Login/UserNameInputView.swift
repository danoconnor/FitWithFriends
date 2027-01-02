//
//  UserNameInputView.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 7/12/25.
//

import SwiftUI

/// Apple only gives us someone's name the first time they sign in, so sometimes we have to ask.
struct UserNameInputView: View {
    private enum Field { case first, last }

    let completion: (String, String) -> Void

    @State private var firstName = ""
    @State private var lastName = ""
    @FocusState private var focus: Field?
    @Environment(\.dismiss) private var dismiss

    private var trimmedFirstName: String { firstName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedLastName: String { lastName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isComplete: Bool { !trimmedFirstName.isEmpty && !trimmedLastName.isEmpty }

    var body: some View {
        FWFTaskSheet(onClose: { dismiss() }) {
            FWFHeadline(first: "What should friends", second: "call you?", style: .title)
            Text("This is the name in every standing.")
                .fwfFont(.detail)
                .foregroundStyle(Color("InkSoft"))

            FWFGroup(dividerInset: 20) {
                field("First name", text: $firstName, field: .first)
                    .textContentType(.givenName)
                    .submitLabel(.next)
                    .onSubmit { focus = .last }
                field("Last name", text: $lastName, field: .last)
                    .textContentType(.familyName)
                    .submitLabel(.done)
                    .onSubmit(finish)
            }

            if !trimmedFirstName.isEmpty || !trimmedLastName.isEmpty {
                FWFAdaptiveStack {
                    FriendFace(userId: "", initials: Racer.initials(firstName: trimmedFirstName, lastName: trimmedLastName), isYou: true)
                    Text([trimmedFirstName, trimmedLastName].filter { !$0.isEmpty }.joined(separator: " "))
                        .fwfFont(.body, weight: .semibold)
                        .foregroundStyle(Color("Ink"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("how friends see you", comment: "Beside the name someone typed")
                        .fwfFont(.detail)
                        .foregroundStyle(Color("InkSoft"))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color("BrandSoft")))
                .accessibilityElement(children: .combine)
            }

            FWFButton("Continue", action: finish)
                .disabled(!isComplete)
                .accessibilityIdentifier("nameContinueButton")
        }
        .onAppear { focus = .first }
    }

    private func field(_ label: LocalizedStringResource, text: Binding<String>, field: Field) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .fwfFont(.caption)
                .foregroundStyle(Color("InkSoft"))
                .accessibilityHidden(true)
            TextField(text: text) { Text(label) }
                .fwfFont(.heading)
                .foregroundStyle(Color("Ink"))
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .focused($focus, equals: field)
                .accessibilityLabel(Text(label))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .onTapGesture { focus = field }
    }

    private func finish() {
        guard isComplete else { return }
        completion(trimmedFirstName, trimmedLastName)
    }
}

#Preview {
    UserNameInputView { _, _ in }
}
