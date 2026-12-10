// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation
import ThunderID

/// A passkey the device created that has not been saved yet.
public struct PendingPasskeyRegistration: Equatable {
    /// The credential the device created.
    public let credential: PasskeyRegistrationCredential
    /// The session token to finish with.
    public let sessionToken: String

    public init(credential: PasskeyRegistrationCredential, sessionToken: String) {
        self.credential = credential
        self.sessionToken = sessionToken
    }
}

/// Reactive wrappers over the signed-in user's own passkeys (`/users/me/passkeys`). These are the user's own
/// requests, so they take no `fetcher`: they go through the SDK's transport like the other `/users/me`
/// operations.
public extension ThunderIDState {
    func mePasskeysQuery() -> ResourceQuery<PasskeyListResponse> {
        let client = client
        return query(key: [UserQueryKeys.myPasskeys]) {
            try await client.getMePasskeys()
        }
    }

    /// Starts adding a passkey and has the device create it through `AuthenticationServices`. The passkey is not
    /// saved until ``saveMePasskeyMutation()`` runs with what this returns.
    ///
    /// - Parameter relyingPartyId: The relying party ID to create the passkey for. When `nil`, the server uses
    ///   the passkey relying party ID of the application the token was issued to.
    func createMePasskeyMutation(relyingPartyId: String? = nil) -> ResourceMutation<Void, PendingPasskeyRegistration> {
        let client = client
        return mutation(
            invalidating: { _ in [] },
            perform: { @MainActor _ in
                let start = try await client.startMePasskeyRegistration(relyingPartyId: relyingPartyId)
                let session = PasskeyAuthSession()
                let inputs = try await session.register(creationOptionsJson: try start.creationOptionsJson())
                guard let credential = PasskeyRegistrationCredential(attestationInputs: inputs) else {
                    throw ThunderIDError(code: .passkeyFailed, message: "The device returned no passkey")
                }
                return PendingPasskeyRegistration(credential: credential, sessionToken: start.sessionToken)
            }
        )
    }

    /// Saves a passkey the device created, with a name that is trimmed (a blank one saves it without a name),
    /// then refetches the passkey list.
    func saveMePasskeyMutation() -> ResourceMutation<(pending: PendingPasskeyRegistration, name: String), Passkey> {
        let client = client
        return mutation(
            invalidating: { _ in [[UserQueryKeys.myPasskeys]] },
            perform: { input in
                try await client.finishMePasskeyRegistration(
                    credential: input.pending.credential,
                    sessionToken: input.pending.sessionToken,
                    name: input.name
                )
            }
        )
    }

    /// Removes one of the signed-in user's passkeys, then refetches the passkey list. With a relying party ID,
    /// it also tells the user's passkey provider the passkey is gone, where the platform supports it (see
    /// ``PasskeyAuthSession/signalUnknownCredential(relyingPartyId:credentialId:)``).
    func deleteMePasskeyMutation(relyingPartyId: String? = nil) -> ResourceMutation<String, Void> {
        let client = client
        return mutation(
            invalidating: { _ in [[UserQueryKeys.myPasskeys]] },
            perform: { passkeyId in
                try await client.deleteMePasskey(passkeyId: passkeyId)
                if let relyingPartyId {
                    await PasskeyAuthSession.signalUnknownCredential(
                        relyingPartyId: relyingPartyId,
                        credentialId: passkeyId
                    )
                }
            }
        )
    }
}
