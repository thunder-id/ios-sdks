// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import ThunderID

/// What ``BasePasskeys`` hands its `content` closure, so the passkeys can be shown with any UI. Removing
/// through `onRemove` does not ask for confirmation, so a custom UI should.
public struct PasskeysState {
    public let passkeys: [Passkey]
    public let isLoading: Bool
    /// Whether the device is creating a passkey.
    public let isAdding: Bool
    /// Whether the device has created a passkey that is waiting for `onSave`.
    public let isNaming: Bool
    /// Whether the created passkey is being saved.
    public let isSaving: Bool
    /// The passkey whose removal is in flight.
    public let removingPasskeyId: String?
    /// A translated message, such as a failed load, add or remove, or `nil` when there is nothing to report.
    public let error: String?
    /// A translated message once an add or remove succeeds.
    public let success: String?
    /// Whether this device can create passkeys.
    public let isSupported: Bool
    /// The longest name the server accepts, for a custom name field.
    public let nameMaxLength: Int
    /// The name to show for a passkey: its own, or a translated "Passkey" when it has none.
    public let displayName: (Passkey) -> String
    /// Asks the device to create a passkey. `nil` when adding is not offered or not supported.
    public let onAdd: (() -> Void)?
    /// Removes a passkey. `nil` when removing is not offered.
    public let onRemove: ((String) -> Void)?
    /// Saves the passkey the device created. The name is trimmed, and an empty one saves the passkey without a
    /// name.
    public let onSave: ((String) -> Void)?
}

/// The signed-in user's passkeys, rendered from the data it is given. Adding one walks through a panel in the
/// card: an introduction, a wait while the device creates the passkey, and a step to name it. Removing one
/// asks for confirmation in the passkey's row, with a warning when it is the last one.
///
/// It holds no SDK state and sends no requests: it reports an add through `onAdd` and `onSave`, and a confirmed
/// remove through `onRemove`. ``Passkeys`` loads the data and runs the actions for you.
public struct BasePasskeys<Content: View>: View {
    @EnvironmentObject private var i18n: ThunderIDI18n
    let passkeys: [Passkey]
    let isLoading: Bool
    let isAdding: Bool
    let isNaming: Bool
    let isSaving: Bool
    let removingPasskeyId: String?
    let error: String?
    let success: String?
    let isSupported: Bool
    let title: String?
    let description: String?
    let cardLayout: Bool
    let onAdd: (() -> Void)?
    let onRemove: ((String) -> Void)?
    let onSave: ((String) -> Void)?
    let content: ((PasskeysState) -> Content)?
    @State private var isAddOpen = false
    @State private var name = ""
    /// The passkey whose removal is waiting for confirmation.
    @State private var confirmingId: String?

    init(
        passkeys: [Passkey],
        isLoading: Bool = false,
        isAdding: Bool = false,
        isNaming: Bool = false,
        isSaving: Bool = false,
        removingPasskeyId: String? = nil,
        error: String? = nil,
        success: String? = nil,
        isSupported: Bool = true,
        title: String? = nil,
        description: String? = nil,
        cardLayout: Bool = true,
        onAdd: (() -> Void)? = nil,
        onRemove: ((String) -> Void)? = nil,
        onSave: ((String) -> Void)? = nil,
        renderContent: ((PasskeysState) -> Content)?
    ) {
        self.passkeys = passkeys
        self.isLoading = isLoading
        self.isAdding = isAdding
        self.isNaming = isNaming
        self.isSaving = isSaving
        self.removingPasskeyId = removingPasskeyId
        self.error = error
        self.success = success
        self.isSupported = isSupported
        self.title = title
        self.description = description
        self.cardLayout = cardLayout
        self.onAdd = onAdd
        self.onRemove = onRemove
        self.onSave = onSave
        self.content = renderContent
    }

    /// - Parameters:
    ///   - error: A failed load, add or remove. It shows in the add panel while that is open, and above the list
    ///     otherwise.
    ///   - success: A message once an add or remove succeeds. A new message closes the add panel.
    ///   - isSupported: Whether this device can create passkeys. When `false`, adding is turned off with an
    ///     explanation.
    ///   - title: Overrides the "Passkeys" heading. Pass an empty string to omit it.
    ///   - description: Overrides the description under the heading. Pass an empty string to omit it.
    ///   - onAdd: Called once the user continues past the introduction, to have the device create a passkey.
    ///     The add button shows only when this is set.
    ///   - onRemove: Called with a passkey's ID once the user confirms removing it. The remove buttons show only
    ///     when this is set.
    ///   - onSave: Called with the name the user typed, or an empty string when they skip naming, to save the
    ///     passkey the device created.
    ///   - content: Renders custom UI in place of the built-in card, from the passkeys, the loading, error and
    ///     success state, and the add, save and remove actions.
    public init(
        passkeys: [Passkey],
        isLoading: Bool = false,
        isAdding: Bool = false,
        isNaming: Bool = false,
        isSaving: Bool = false,
        removingPasskeyId: String? = nil,
        error: String? = nil,
        success: String? = nil,
        isSupported: Bool = true,
        title: String? = nil,
        description: String? = nil,
        cardLayout: Bool = true,
        onAdd: (() -> Void)? = nil,
        onRemove: ((String) -> Void)? = nil,
        onSave: ((String) -> Void)? = nil,
        @ViewBuilder content: @escaping (PasskeysState) -> Content
    ) {
        self.init(
            passkeys: passkeys,
            isLoading: isLoading,
            isAdding: isAdding,
            isNaming: isNaming,
            isSaving: isSaving,
            removingPasskeyId: removingPasskeyId,
            error: error,
            success: success,
            isSupported: isSupported,
            title: title,
            description: description,
            cardLayout: cardLayout,
            onAdd: onAdd,
            onRemove: onRemove,
            onSave: onSave,
            renderContent: content
        )
    }

    public var body: some View {
        if let content {
            content(renderState)
        } else if cardLayout {
            defaultBody
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.02)))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.1), lineWidth: 1))
        } else {
            defaultBody
        }
    }

    var renderState: PasskeysState {
        PasskeysState(
            passkeys: passkeys,
            isLoading: isLoading,
            isAdding: isAdding,
            isNaming: isNaming,
            isSaving: isSaving,
            removingPasskeyId: removingPasskeyId,
            error: error,
            success: success,
            isSupported: isSupported,
            nameMaxLength: Passkey.nameMaxLength,
            displayName: displayName,
            onAdd: isSupported ? onAdd : nil,
            onRemove: onRemove,
            onSave: onSave
        )
    }

    private func displayName(_ passkey: Passkey) -> String {
        PasskeyParts.displayName(passkey, unnamed: i18n.resolve("user.passkeys.unnamed"))
    }

    /// The add panel stays open while the device or the server is working, so the flow can't be lost.
    private var isAddPanelOpen: Bool { isAddOpen || isAdding || isNaming || isSaving }

    private var isBusy: Bool { isAdding || isNaming || isSaving || removingPasskeyId != nil }

    private var defaultBody: some View {
        let heading = title ?? i18n.resolve("user.passkeys.heading")
        return AdminSection(
            identifier: "passkeys",
            title: heading.isEmpty ? nil : heading,
            description: description ?? i18n.resolve("user.passkeys.description")
        ) {
            if let error, !isAddPanelOpen {
                AdminErrorBanner(message: error)
            }
            if let success {
                PasskeySuccessBanner(message: success)
            }
            if isLoading && passkeys.isEmpty {
                AdminLoadingRow(label: i18n.resolve("user.passkeys.heading"))
            } else if passkeys.isEmpty {
                Text(i18n.resolve("user.passkeys.empty"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .accessibilityIdentifier("passkeys-empty")
            }
            list
            addSection
        }
        .accessibilityAddTraits(isLoading || isBusy ? .updatesFrequently : [])
        .onChange(of: success) { newValue in
            guard newValue != nil else { return }
            isAddOpen = false
            name = ""
        }
        .onChange(of: passkeys) { current in
            // A passkey that leaves the list while it awaits confirmation takes its cancel control with it.
            if let confirmingId, !current.contains(where: { $0.id == confirmingId }) { self.confirmingId = nil }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(passkeys.enumerated()), id: \.element.id) { index, passkey in
                if index > 0 {
                    Divider()
                }
                PasskeyRow(
                    i18n: i18n,
                    name: displayName(passkey),
                    passkeyId: passkey.id,
                    isLast: passkeys.count == 1,
                    isConfirming: confirmingId == passkey.id,
                    isRemoving: removingPasskeyId == passkey.id,
                    isRemoveDisabled: isBusy || isAddPanelOpen || confirmingId != nil,
                    onRequestRemove: onRemove.map { _ in { confirmingId = passkey.id } },
                    onCancelRemove: { confirmingId = nil },
                    onConfirmRemove: {
                        confirmingId = nil
                        onRemove?(passkey.id)
                    }
                )
            }
        }
    }

    @ViewBuilder private var addSection: some View {
        if let onAdd {
            if !isSupported {
                FlowNoticeBanner(message: i18n.resolve("user.passkeys.error.unsupported"))
                    .accessibilityIdentifier("passkeys-unsupported")
            } else if isAddPanelOpen {
                PasskeyAddPanel(
                    i18n: i18n,
                    step: PasskeyParts.addStep(isAdding: isAdding, isNaming: isNaming, isSaving: isSaving),
                    name: $name,
                    error: error,
                    isSaving: isSaving,
                    onCancel: { isAddOpen = false },
                    onContinue: onAdd,
                    onSkip: { onSave?("") },
                    onSave: { onSave?(name) }
                )
            } else {
                Button {
                    isAddOpen = true
                } label: {
                    Label(i18n.resolve("user.passkeys.add"), systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .disabled(isBusy || confirmingId != nil)
                .accessibilityIdentifier("passkeys-add")
            }
        }
    }
}

public extension BasePasskeys where Content == EmptyView {
    /// - Parameters:
    ///   - title: Overrides the "Passkeys" heading. Pass an empty string to omit it.
    ///   - description: Overrides the description under the heading. Pass an empty string to omit it.
    init(
        passkeys: [Passkey],
        isLoading: Bool = false,
        isAdding: Bool = false,
        isNaming: Bool = false,
        isSaving: Bool = false,
        removingPasskeyId: String? = nil,
        error: String? = nil,
        success: String? = nil,
        isSupported: Bool = true,
        title: String? = nil,
        description: String? = nil,
        cardLayout: Bool = true,
        onAdd: (() -> Void)? = nil,
        onRemove: ((String) -> Void)? = nil,
        onSave: ((String) -> Void)? = nil
    ) {
        self.init(
            passkeys: passkeys,
            isLoading: isLoading,
            isAdding: isAdding,
            isNaming: isNaming,
            isSaving: isSaving,
            removingPasskeyId: removingPasskeyId,
            error: error,
            success: success,
            isSupported: isSupported,
            title: title,
            description: description,
            cardLayout: cardLayout,
            onAdd: onAdd,
            onRemove: onRemove,
            onSave: onSave,
            renderContent: nil
        )
    }
}
