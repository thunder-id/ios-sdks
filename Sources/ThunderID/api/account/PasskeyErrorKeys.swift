// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Translation keys for the passkey failures a user can act on, keyed by the server's error code. The same
/// codes and keys as every SDK's `Passkeys`.
private let passkeyServerErrorKeys: [String: String] = [
    "PSK-1010": "user.passkeys.error.not_found",
    "PSK-1016": "user.passkeys.error.name_too_long",
    "SPK-1002": "user.passkeys.error.delegated",
    "SPK-1003": "user.passkeys.error.relying_party"
]

/// Translation keys for the failures the device raises while it creates a passkey.
private let passkeyCeremonyErrorKeys: [ThunderIDErrorCode: String] = [
    .passkeyAlreadyRegistered: "user.passkeys.error.already_registered",
    .passkeyNotSupported: "user.passkeys.error.unsupported",
    .passkeyCancelled: "user.passkeys.error.cancelled"
]

/// Picks the translation key for a failed passkey list, add or remove. The server's passkey error codes and
/// the failures the device raises while it creates the passkey get their own message; a `403` without one of
/// those codes, such as a suspended account, says the account cannot change its passkeys, and a `404` that
/// the passkey no longer exists; anything else falls back to `fallbackKey`.
///
/// - Parameters:
///   - error: The error the operation threw.
///   - fallbackKey: The key to use when the error has no message of its own, such as
///     `user.passkeys.error.add`.
/// - Returns: The translation key to show.
public func resolvePasskeyErrorKey(_ error: Error, fallbackKey: String) -> String {
    guard let error = error as? ThunderIDError else { return fallbackKey }
    if let serverCode = error.serverError?.code, let key = passkeyServerErrorKeys[serverCode] {
        return key
    }
    if let key = passkeyCeremonyErrorKeys[error.code] {
        return key
    }
    switch error.code {
    case .forbidden: return "user.passkeys.error.forbidden"
    case .notFound: return "user.passkeys.error.not_found"
    default: return fallbackKey
    }
}
