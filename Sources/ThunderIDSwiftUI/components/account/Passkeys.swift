// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import ThunderID

/// Lets the signed-in user see, add and remove their own passkeys.
///
/// It lists the passkeys at `GET /users/me/passkeys`. Adding one starts at
/// `POST /users/me/passkeys/register/start` and has the device create the passkey through
/// `AuthenticationServices`, then saves it with the name the user gives it at
/// `POST /users/me/passkeys/register/finish`. Removing one, after a confirmation, calls
/// `DELETE /users/me/passkeys/{id}`, then tells the user's passkey provider where the platform supports it and
/// `relyingPartyId` is set. Every request carries the access token the SDK holds.
///
/// The app must be associated with the relying party's domain for web credentials (the
/// `webcredentials:` associated domain) for the device to create a passkey for it.
///
/// ```swift
/// Passkeys(relyingPartyId: "example.com", onAdd: { passkey in print("Added \(passkey.id)") })
///
/// // A custom UI that keeps the data loading and actions
/// Passkeys { state in
///     ForEach(state.passkeys) { passkey in
///         Text(state.displayName(passkey))
///     }
/// }
/// ```
public struct Passkeys<Content: View>: View {
    @EnvironmentObject private var thunderState: ThunderIDState
    let relyingPartyId: String?
    let title: String?
    let description: String?
    let cardLayout: Bool
    let onAdd: ((Passkey) -> Void)?
    let onRemove: ((String) -> Void)?
    let content: ((PasskeysState) -> Content)?

    init(
        relyingPartyId: String? = nil,
        title: String? = nil,
        description: String? = nil,
        cardLayout: Bool = true,
        onAdd: ((Passkey) -> Void)? = nil,
        onRemove: ((String) -> Void)? = nil,
        renderContent: ((PasskeysState) -> Content)?
    ) {
        self.relyingPartyId = relyingPartyId
        self.title = title
        self.description = description
        self.cardLayout = cardLayout
        self.onAdd = onAdd
        self.onRemove = onRemove
        self.content = renderContent
    }

    /// - Parameters:
    ///   - relyingPartyId: The relying party ID to create passkeys for. When `nil`, the server uses the passkey
    ///     relying party ID of the application the token was issued to. Set it to also tell the user's passkey
    ///     provider when a passkey is removed.
    ///   - title: Overrides the "Passkeys" heading. Pass an empty string to omit it.
    ///   - description: Overrides the description under the heading. Pass an empty string to omit it.
    ///   - onAdd: Called with the new passkey once it has been added.
    ///   - onRemove: Called with a passkey's ID once it has been removed.
    ///   - content: Renders custom UI in place of the built-in card. See ``BasePasskeys``.
    public init(
        relyingPartyId: String? = nil,
        title: String? = nil,
        description: String? = nil,
        cardLayout: Bool = true,
        onAdd: ((Passkey) -> Void)? = nil,
        onRemove: ((String) -> Void)? = nil,
        @ViewBuilder content: @escaping (PasskeysState) -> Content
    ) {
        self.init(
            relyingPartyId: relyingPartyId,
            title: title,
            description: description,
            cardLayout: cardLayout,
            onAdd: onAdd,
            onRemove: onRemove,
            renderContent: content
        )
    }

    public var body: some View {
        // Keyed to the signed-in account too, so a sign-out or a different user drops the listed passkeys and
        // any registration still waiting for a name.
        PasskeysHost(state: thunderState, props: self)
            .id(PasskeysHostIdentity(
                relyingPartyId: relyingPartyId,
                isSignedIn: thunderState.isSignedIn,
                account: thunderState.user?.sub
            ))
    }
}

private struct PasskeysHostIdentity: Hashable {
    let relyingPartyId: String?
    let isSignedIn: Bool
    let account: String?
}

public extension Passkeys where Content == EmptyView {
    /// - Parameters:
    ///   - relyingPartyId: The relying party ID to create passkeys for. When `nil`, the server uses the passkey
    ///     relying party ID of the application the token was issued to. Set it to also tell the user's passkey
    ///     provider when a passkey is removed.
    ///   - onAdd: Called with the new passkey once it has been added.
    ///   - onRemove: Called with a passkey's ID once it has been removed.
    init(
        relyingPartyId: String? = nil,
        title: String? = nil,
        description: String? = nil,
        cardLayout: Bool = true,
        onAdd: ((Passkey) -> Void)? = nil,
        onRemove: ((String) -> Void)? = nil
    ) {
        self.init(
            relyingPartyId: relyingPartyId,
            title: title,
            description: description,
            cardLayout: cardLayout,
            onAdd: onAdd,
            onRemove: onRemove,
            renderContent: nil
        )
    }
}

/// How long a success message, or an error from adding or removing a passkey, stays before it clears.
private let passkeyMessageTimeout: UInt64 = 5_000_000_000

private struct PasskeysHost<Content: View>: View {
    @EnvironmentObject private var i18n: ThunderIDI18n
    @StateObject private var list: ResourceQuery<PasskeyListResponse>
    @StateObject private var create: ResourceMutation<Void, PendingPasskeyRegistration>
    @StateObject private var save: ResourceMutation<(pending: PendingPasskeyRegistration, name: String), Passkey>
    @StateObject private var remove: ResourceMutation<String, Void>
    @State private var actionErrorKey: String?
    @State private var successKey: String?
    @State private var removingPasskeyId: String?
    @State private var pending: PendingPasskeyRegistration?
    let props: Passkeys<Content>

    init(state: ThunderIDState, props: Passkeys<Content>) {
        _list = StateObject(wrappedValue: state.mePasskeysQuery())
        _create = StateObject(wrappedValue: state.createMePasskeyMutation(relyingPartyId: props.relyingPartyId))
        _save = StateObject(wrappedValue: state.saveMePasskeyMutation())
        _remove = StateObject(wrappedValue: state.deleteMePasskeyMutation(relyingPartyId: props.relyingPartyId))
        self.props = props
    }

    var body: some View {
        BasePasskeys(
            passkeys: list.data?.passkeys ?? [],
            isLoading: list.isLoading,
            isAdding: create.isLoading,
            isNaming: pending != nil && !save.isLoading,
            isSaving: save.isLoading,
            removingPasskeyId: removingPasskeyId,
            error: errorKey.map { i18n.resolve($0) },
            success: successKey.map { i18n.resolve($0) },
            title: props.title,
            description: props.description,
            cardLayout: props.cardLayout,
            onAdd: { Task { await add() } },
            onRemove: { passkeyId in Task { await removePasskey(passkeyId) } },
            onSave: { name in Task { await savePasskey(name) } },
            renderContent: props.content
        )
        .task { await list.refetch() }
        .task(id: successKey) { await clear(after: successKey) { successKey = nil } }
        .task(id: actionErrorKey) { await clear(after: actionErrorKey) { actionErrorKey = nil } }
    }

    private var errorKey: String? {
        if let actionErrorKey { return actionErrorKey }
        return list.error.map { resolvePasskeyErrorKey($0, fallbackKey: "user.passkeys.error.load") }
    }

    /// Clears a message once it has shown for a while, unless it changed first.
    private func clear(after key: String?, _ reset: () -> Void) async {
        guard key != nil else { return }
        try? await Task.sleep(nanoseconds: passkeyMessageTimeout)
        if !Task.isCancelled { reset() }
    }

    private func add() async {
        actionErrorKey = nil
        successKey = nil
        do {
            pending = try await create.mutateThrowing(())
        } catch is CancellationError {
            return
        } catch {
            actionErrorKey = resolvePasskeyErrorKey(error, fallbackKey: "user.passkeys.error.add")
        }
    }

    private func savePasskey(_ name: String) async {
        guard let pending else { return }
        actionErrorKey = nil
        do {
            let typed = PasskeyParts.capped(PasskeyParts.trimmed(name))
            let passkey = try await save.mutateThrowing((pending: pending, name: typed))
            self.pending = nil
            successKey = "user.passkeys.add.success"
            props.onAdd?(passkey)
        } catch {
            // The registration can't be finished once it fails, so drop it and show the error.
            self.pending = nil
            actionErrorKey = resolvePasskeyErrorKey(error, fallbackKey: "user.passkeys.error.add")
        }
    }

    private func removePasskey(_ passkeyId: String) async {
        actionErrorKey = nil
        successKey = nil
        removingPasskeyId = passkeyId
        defer { removingPasskeyId = nil }
        do {
            try await remove.mutateThrowing(passkeyId)
            successKey = "user.passkeys.remove.success"
            props.onRemove?(passkeyId)
        } catch {
            actionErrorKey = resolvePasskeyErrorKey(error, fallbackKey: "user.passkeys.error.remove")
        }
    }
}
