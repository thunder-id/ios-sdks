// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import ThunderID

/// The Credentials panel of the user details: one row per credential a reset link can be sent for. Each
/// send asks for confirmation first, since the current value stops working once the link is sent.
struct UserCredentialResetPanel: View {
    let i18n: ThunderIDI18n
    let userName: String
    let credentials: [String]
    let isHeld: Bool
    let isSending: Bool
    let isBusy: Bool
    let onSend: (String) -> Void

    var body: some View {
        AdminPanel(title: i18n.resolve("admin.users.details.credentials")) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(credentials, id: \.self) { name in
                    UserCredentialResetRow(
                        i18n: i18n,
                        name: name,
                        confirmText: i18n.resolve(
                            "admin.users.details.credentials.reset_confirm",
                            ["name": userName, "credential": name]
                        ),
                        isSending: isSending,
                        isDisabled: isHeld || isSending || isBusy,
                        heldReason: isHeld ? i18n.resolve("admin.users.details.credentials.held") : nil
                    ) { onSend(name) }
                    if name != credentials.last {
                        Divider()
                    }
                }
                if isHeld {
                    Text(i18n.resolve("admin.users.details.credentials.held"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("admin-user-details-credentials-held")
                }
            }
        }
        .accessibilityIdentifier("admin-user-details-credentials")
    }
}

/// A credential with the action that sends the user a reset link for it, drawn like the Verify action.
struct UserCredentialResetRow: View {
    let i18n: ThunderIDI18n
    let name: String
    let confirmText: String
    let isSending: Bool
    let isDisabled: Bool
    let heldReason: String?
    let onConfirm: () -> Void

    @State private var isConfirming = false

    var body: some View {
        let title = i18n.resolve("admin.users.details.credentials.reset")
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(name).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Button { isConfirming = true } label: {
                ZStack {
                    Label(title, systemImage: "paperplane")
                        .foregroundStyle(isDisabled ? Color.secondary : Color.accentColor)
                        .opacity(isSending ? 0 : 1)
                    if isSending {
                        ProgressView().accessibilityHidden(true)
                    }
                }
                .font(.footnote.weight(.medium))
                .padding(.vertical, 5)
            }
            .buttonStyle(.borderless)
            .disabled(isDisabled)
            .accessibilityLabel("\(title): \(name)")
            .accessibilityHint(heldReason ?? "")
            .accessibilityIdentifier("admin-user-details-credential-reset-\(name)")
        }
        .font(.subheadline)
        .alert(confirmText, isPresented: $isConfirming) {
            Button(i18n.resolve("admin.common.actions.cancel"), role: .cancel) {}
            Button(i18n.resolve("admin.common.actions.confirm")) {
                guard !isDisabled else { return }
                onConfirm()
            }
            .accessibilityIdentifier("admin-user-details-credential-reset-\(name)-confirm")
        }
    }
}
