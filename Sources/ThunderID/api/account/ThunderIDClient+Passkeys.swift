// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// The signed-in user's passkeys, through the self-service API under `/users/me/passkeys`. These are the
/// user's own requests: they carry the user's token through the SDK's own transport, like the other
/// `/users/me` operations, and never `ThunderIDConfig.http.fetcher`.
///
/// Adding a passkey takes three steps: ``startMePasskeyRegistration(relyingPartyId:)`` returns the creation
/// options, ``PasskeyAuthSession/register(creationOptionsJson:)`` has the device create the passkey, and
/// ``finishMePasskeyRegistration(credential:sessionToken:name:)`` saves it.
public extension ThunderIDClient {
    /// Returns the signed-in user's passkeys. The list is not paged.
    func getMePasskeys() async throws -> PasskeyListResponse {
        try await sendMePasskeys("GET")
    }

    /// Starts adding a passkey for the signed-in user, and returns the WebAuthn creation options for the device
    /// and the session token to finish with.
    ///
    /// - Parameter relyingPartyId: The relying party ID to create the passkey for: a domain the app is
    ///   associated with for web credentials. When `nil`, the server uses the passkey relying party ID of the
    ///   application the token was issued to.
    func startMePasskeyRegistration(relyingPartyId: String? = nil) async throws -> PasskeyRegistrationStartResponse {
        let body = try JSONEncoder().encode(StartMePasskeyRegistrationRequest(relyingPartyId: relyingPartyId))
        return try await sendMePasskeys("POST", ["register", "start"], body: body)
    }

    /// Saves the passkey the device created for the signed-in user, and returns it.
    ///
    /// - Parameters:
    ///   - credential: The credential the device created.
    ///   - sessionToken: The session token ``startMePasskeyRegistration(relyingPartyId:)`` returned.
    ///   - name: A name for the passkey, up to ``Passkey/nameMaxLength`` characters, so the user can tell their
    ///     passkeys apart. It is trimmed, and a blank one saves the passkey without a name.
    func finishMePasskeyRegistration(
        credential: PasskeyRegistrationCredential,
        sessionToken: String,
        name: String? = nil
    ) async throws -> Passkey {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = FinishMePasskeyRegistrationRequest(
            name: trimmed?.isEmpty == false ? trimmed : nil,
            publicKeyCredential: credential,
            sessionToken: sessionToken
        )
        return try await sendMePasskeys("POST", ["register", "finish"], body: try JSONEncoder().encode(request))
    }

    /// Removes one of the signed-in user's passkeys.
    func deleteMePasskey(passkeyId: String) async throws {
        guard !passkeyId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ThunderIDError(code: .invalidInput, message: "A passkey identifier is required")
        }
        let _: EmptyResponse = try await sendMePasskeys("DELETE", [passkeyId])
    }
}

private extension ThunderIDClient {
    /// Sends a request to `/users/me/passkeys/{segments...}`, each segment percent-encoded on its own. The
    /// registration requests carry a challenge and a session token, so their bodies are never logged.
    func sendMePasskeys<T: Decodable>(
        _ method: String,
        _ segments: [String] = [],
        body: Data? = nil
    ) async throws -> T {
        try requireInitialized()
        guard let httpClient else {
            throw ThunderIDError(code: .sdkNotInitialized, message: "Call initialize() before using the SDK")
        }
        var path = "/users/me/passkeys"
        for segment in segments {
            path += "/" + (segment.addingPercentEncoding(withAllowedCharacters: ManagementPath.allowed) ?? segment)
        }
        let url = try httpClient.requireURL(forPath: path)
        return try await httpClient.send(method: method, url: url, body: body, isSensitive: body != nil)
    }
}
