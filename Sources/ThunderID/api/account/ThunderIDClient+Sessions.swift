// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// The signed-in user's live sessions, through the self-service API under `/users/me/sessions`. These are the
/// user's own requests: they carry the user's token through the SDK's own transport, like the other
/// `/users/me` operations, and never `ThunderIDConfig.http.fetcher`.
public extension ThunderIDClient {
    /// Returns a page of the signed-in user's live sessions, most recently active first. The session that
    /// issued the access token has `isCurrent` set.
    func getMeSessions(limit: Int? = nil, offset: Int? = nil) async throws -> ManagedSessionListResponse {
        try await sendMeSessions("GET", query: .page(limit, offset))
    }

    /// Revokes one of the signed-in user's sessions, signing it out, and returns the session revoked. A
    /// session the user does not have, or no longer has, is left as it is and revokes nothing.
    @discardableResult
    func revokeMeSession(sessionId: String) async throws -> ManagedSessionRevocationResponse {
        guard !sessionId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ThunderIDError(code: .invalidInput, message: "A session identifier is required")
        }
        return try await sendMeSessions("DELETE", sessionId: sessionId)
    }

    /// Revokes the signed-in user's sessions, signing them out, and returns the sessions revoked. Set
    /// `excludeCurrent` to keep the session that issued the access token, so the user stays signed in; the
    /// server refuses that when the token identifies no session. Without it the current session is revoked
    /// too, which ends the token this call was made with.
    @discardableResult
    func revokeMeSessions(excludeCurrent: Bool = false) async throws -> ManagedSessionRevocationResponse {
        try await sendMeSessions("DELETE", query: .management([("excludeCurrent", excludeCurrent ? "true" : nil)]))
    }
}

private extension ThunderIDClient {
    /// Sends a request to `/users/me/sessions`, or to `/users/me/sessions/{sessionId}` with the identifier
    /// percent-encoded.
    func sendMeSessions<T: Decodable>(
        _ method: String,
        sessionId: String? = nil,
        query: [URLQueryItem] = []
    ) async throws -> T {
        try requireInitialized()
        guard let httpClient else {
            throw ThunderIDError(code: .sdkNotInitialized, message: "Call initialize() before using the SDK")
        }
        var path = "/users/me/sessions"
        if let sessionId {
            path += "/" + (sessionId.addingPercentEncoding(withAllowedCharacters: ManagementPath.allowed) ?? sessionId)
        }
        guard var components = URLComponents(
            url: try httpClient.requireURL(forPath: path),
            resolvingAgainstBaseURL: false
        ) else {
            throw ThunderIDError(code: .invalidConfiguration, message: "Invalid URL for \(path)")
        }
        if !query.isEmpty {
            components.queryItems = query
        }
        guard let url = components.url else {
            throw ThunderIDError(code: .invalidConfiguration, message: "Invalid URL for \(path)")
        }
        return try await httpClient.send(method: method, url: url)
    }
}
