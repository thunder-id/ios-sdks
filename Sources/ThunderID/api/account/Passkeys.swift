// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// One of the signed-in user's passkeys.
public struct Passkey: Codable, Equatable, Identifiable {
    /// The longest name the server accepts for a passkey.
    public static let nameMaxLength = 64

    /// The base64url-encoded credential ID.
    public let id: String
    /// The name the user gave the passkey, if any. The server sets no default.
    public let name: String?

    public init(id: String, name: String? = nil) {
        self.id = id
        self.name = name
    }
}

/// The signed-in user's passkeys, as `GET /users/me/passkeys` returns them. The list is not paged.
public struct PasskeyListResponse: Codable, Equatable {
    public let passkeys: [Passkey]

    public init(passkeys: [Passkey] = []) {
        self.passkeys = passkeys
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // An empty list the server leaves out reads as empty.
        passkeys = try container.decodeIfPresent([Passkey].self, forKey: .passkeys) ?? []
    }
}

/// What the server returns when adding a passkey starts.
public struct PasskeyRegistrationStartResponse: Codable {
    /// The WebAuthn `PublicKeyCredentialCreationOptions`, with binary fields base64url-encoded.
    public let publicKeyCredentialCreationOptions: [String: AnyCodable]
    /// The token to send back when finishing.
    public let sessionToken: String

    public init(publicKeyCredentialCreationOptions: [String: AnyCodable], sessionToken: String) {
        self.publicKeyCredentialCreationOptions = publicKeyCredentialCreationOptions
        self.sessionToken = sessionToken
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sessionToken = try container.decode(String.self, forKey: .sessionToken)
        // The options are an object; a server that sends them JSON-encoded, as sign-in flows do, is read too.
        if let encoded = try? container.decode(String.self, forKey: .publicKeyCredentialCreationOptions) {
            publicKeyCredentialCreationOptions = try JSONDecoder().decode(
                [String: AnyCodable].self,
                from: Data(encoded.utf8)
            )
        } else {
            publicKeyCredentialCreationOptions = try container.decode(
                [String: AnyCodable].self,
                forKey: .publicKeyCredentialCreationOptions
            )
        }
    }

    /// The creation options as a JSON string, the form ``PasskeyAuthSession/register(creationOptionsJson:)``
    /// takes.
    public func creationOptionsJson() throws -> String {
        let data = try JSONEncoder().encode(publicKeyCredentialCreationOptions)
        guard let json = String(bytes: data, encoding: .utf8) else {
            throw ThunderIDError(code: .passkeyFailed, message: "Invalid passkey creation options")
        }
        return json
    }
}

/// The credential the device created, with binary fields base64url-encoded.
public struct PasskeyRegistrationCredential: Codable, Equatable {
    public struct Response: Codable, Equatable {
        public let attestationObject: String
        public let clientDataJSON: String

        public init(attestationObject: String, clientDataJSON: String) {
            self.attestationObject = attestationObject
            self.clientDataJSON = clientDataJSON
        }
    }

    public let id: String
    public let rawId: String
    public let response: Response
    public let type: String

    public init(id: String, rawId: String? = nil, response: Response, type: String = "public-key") {
        self.id = id
        self.rawId = rawId ?? id
        self.response = response
        self.type = type
    }

    /// Reads the credential from what ``PasskeyAuthSession/register(creationOptionsJson:)`` returns: its
    /// `credentialId`, `clientDataJSON` and `attestationObject`. `nil` when one of them is missing.
    public init?(attestationInputs inputs: [String: String]) {
        guard let id = inputs["credentialId"],
              let clientDataJSON = inputs["clientDataJSON"],
              let attestationObject = inputs["attestationObject"] else {
            return nil
        }
        self.init(id: id, response: Response(attestationObject: attestationObject, clientDataJSON: clientDataJSON))
    }
}

/// The body of `POST /users/me/passkeys/register/finish`.
struct FinishMePasskeyRegistrationRequest: Encodable {
    let name: String?
    let publicKeyCredential: PasskeyRegistrationCredential
    let sessionToken: String
}

/// The body of `POST /users/me/passkeys/register/start`.
struct StartMePasskeyRegistrationRequest: Encodable {
    let relyingPartyId: String?
}
