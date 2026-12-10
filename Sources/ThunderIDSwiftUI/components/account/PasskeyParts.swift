// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import ThunderID

/// The pieces of ``BasePasskeys`` that read a passkey or a name.
enum PasskeyParts {
    /// The benefits listed when the user starts adding a passkey.
    static let benefitKeys = ["user.passkeys.add.intro.no_password", "user.passkeys.add.intro.phishing"]

    /// The step the add panel shows.
    enum AddStep: Equatable {
        /// What a passkey is for, before the device is asked to create one.
        case intro
        /// The device is creating the passkey.
        case waiting
        /// The device created the passkey, which waits for a name.
        case naming
    }

    static func addStep(isAdding: Bool, isNaming: Bool, isSaving: Bool) -> AddStep {
        if isNaming || isSaving { return .naming }
        return isAdding ? .waiting : .intro
    }

    /// A passkey's own name, or `unnamed` when it has none.
    static func displayName(_ passkey: Passkey, unnamed: String) -> String {
        guard let name = passkey.name, !name.isEmpty else { return unnamed }
        return name
    }

    /// A typed name without surrounding whitespace. An empty result saves the passkey without a name.
    static func trimmed(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A typed name cut to the longest the server accepts.
    static func capped(_ name: String) -> String {
        String(name.prefix(Passkey.nameMaxLength))
    }
}

/// A translated success message, announced to assistive technologies.
struct PasskeySuccessBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
            Text(message)
                .font(.subheadline)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.green.opacity(0.12))
        .cornerRadius(8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("passkeys-success")
    }
}

/// One passkey: its name and a remove button, which asks for confirmation in the row.
struct PasskeyRow: View {
    let i18n: ThunderIDI18n
    let name: String
    let passkeyId: String
    /// Whether this is the user's only passkey, which gets a stronger warning before it is removed.
    let isLast: Bool
    let isConfirming: Bool
    let isRemoving: Bool
    let isRemoveDisabled: Bool
    /// Asks to confirm removing the passkey. `nil` when removing is not offered.
    let onRequestRemove: (() -> Void)?
    let onCancelRemove: () -> Void
    let onConfirmRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "key.fill")
                    .frame(width: 28, height: 28)
                    .foregroundColor(.accentColor)
                    .accessibilityHidden(true)
                Text(name)
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let onRequestRemove, !isConfirming {
                    removeButton(onRequestRemove)
                }
            }
            if isConfirming {
                confirmation
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("passkeys-passkey-\(passkeyId)")
    }

    private func removeButton(_ action: @escaping () -> Void) -> some View {
        Button(role: .destructive, action: action) {
            if isRemoving {
                ProgressView()
            } else {
                Image(systemName: "trash")
            }
        }
        .buttonStyle(.borderless)
        .disabled(isRemoveDisabled)
        .accessibilityLabel(i18n.resolve("user.passkeys.remove"))
        .accessibilityValue(name)
        .accessibilityIdentifier("passkeys-remove-\(passkeyId)")
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(i18n.resolve("user.passkeys.remove.confirm.description", ["name": name]))
                .font(.subheadline)
                .foregroundColor(.secondary)
            if isLast {
                FlowNoticeBanner(message: i18n.resolve("user.passkeys.remove.confirm.last"))
                    .accessibilityIdentifier("passkeys-last-warning")
            }
            HStack {
                Button(i18n.resolve("user.passkeys.cancel"), action: onCancelRemove)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("passkeys-cancel-remove")
                Button(i18n.resolve("user.passkeys.remove"), role: .destructive, action: onConfirmRemove)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("passkeys-confirm-remove-\(passkeyId)")
            }
        }
        .padding(.leading, 38)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(i18n.resolve("user.passkeys.remove.confirm.heading"))
    }
}

/// The panel that walks through adding a passkey: an introduction, a wait while the device creates the
/// passkey, and a step to name it.
struct PasskeyAddPanel: View {
    let i18n: ThunderIDI18n
    let step: PasskeyParts.AddStep
    @Binding var name: String
    let error: String?
    let isSaving: Bool
    let onCancel: () -> Void
    let onContinue: () -> Void
    let onSkip: () -> Void
    let onSave: () -> Void
    @FocusState private var isNameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch step {
            case .intro: intro
            case .waiting: waiting
            case .naming: naming
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(i18n.resolve("user.passkeys.add"))
        .accessibilityIdentifier("passkeys-add-panel")
    }

    private var intro: some View {
        Group {
            Image(systemName: "person.badge.key.fill")
                .font(.title2)
                .foregroundColor(.accentColor)
                .accessibilityHidden(true)
            Text(i18n.resolve("user.passkeys.add"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(i18n.resolve("user.passkeys.add.intro.description"))
                .font(.subheadline)
                .foregroundColor(.secondary)
            ForEach(PasskeyParts.benefitKeys, id: \.self) { key in
                Label(i18n.resolve(key), systemImage: "checkmark")
                    .font(.subheadline)
            }
            errorBanner
            HStack {
                Button(i18n.resolve("user.passkeys.cancel"), action: onCancel)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("passkeys-cancel")
                Button(i18n.resolve("user.passkeys.add.continue"), action: onContinue)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("passkeys-continue")
            }
        }
    }

    private var waiting: some View {
        HStack(alignment: .top, spacing: 12) {
            ProgressView()
            VStack(alignment: .leading, spacing: 4) {
                Text(i18n.resolve("user.passkeys.add.waiting.heading"))
                    .font(.headline)
                Text(i18n.resolve("user.passkeys.add.waiting.description"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("passkeys-waiting")
    }

    private var naming: some View {
        Group {
            Label(i18n.resolve("user.passkeys.add.created.heading"), systemImage: "checkmark.circle.fill")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(i18n.resolve("user.passkeys.add.created.description"))
                .font(.subheadline)
                .foregroundColor(.secondary)
            nameField
            errorBanner
            HStack {
                Button(i18n.resolve("user.passkeys.add.skip"), action: onSkip)
                    .buttonStyle(.bordered)
                    .disabled(isSaving)
                    .accessibilityIdentifier("passkeys-skip")
                Button(action: onSave) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Text(i18n.resolve("user.passkeys.add.save"))
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isSaving || PasskeyParts.trimmed(name).isEmpty)
                .accessibilityIdentifier("passkeys-save")
            }
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(i18n.resolve("user.passkeys.add.name.label"))
                .font(.subheadline.weight(.medium))
            TextField(i18n.resolve("user.passkeys.add.name.placeholder"), text: $name)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .focused($isNameFocused)
                .disabled(isSaving)
                .submitLabel(.done)
                .onSubmit {
                    if !PasskeyParts.trimmed(name).isEmpty { onSave() }
                }
                .onChange(of: name) { typed in
                    let capped = PasskeyParts.capped(typed)
                    if capped != typed { name = capped }
                }
                .accessibilityLabel(i18n.resolve("user.passkeys.add.name.label"))
                .accessibilityIdentifier("passkeys-name")
            Text("\(name.count)/\(Passkey.nameMaxLength)")
                .font(.caption)
                .foregroundColor(.secondary)
                .accessibilityHidden(true)
        }
        // Move focus into the name field once the device has created the passkey.
        .onAppear { isNameFocused = true }
    }

    @ViewBuilder private var errorBanner: some View {
        if let error {
            AdminErrorBanner(message: error)
        }
    }
}
