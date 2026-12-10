// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation
import ThunderID

/// Reactive wrappers over the signed-in user's own sessions (`/users/me/sessions`). These are the user's own
/// requests, so they take no `fetcher`: they go through the SDK's transport like the other `/users/me`
/// operations.
public extension ThunderIDState {
    func meSessionsQuery(limit: Int? = nil, offset: Int? = nil) -> ResourceQuery<ManagedSessionListResponse> {
        let client = client
        return query(key: listKey(SessionQueryKeys.meSessions, ["limit": limit, "offset": offset])) {
            try await client.getMeSessions(limit: limit, offset: offset)
        }
    }

    /// Revokes one of the signed-in user's sessions, or every session but the current one when the input is
    /// `nil`, then refetches the session list.
    func revokeMeSessionMutation() -> ResourceMutation<String?, ManagedSessionRevocationResponse> {
        let client = client
        return mutation(
            invalidating: { _ in [[SessionQueryKeys.meSessions]] },
            perform: { sessionId in
                if let sessionId {
                    return try await client.revokeMeSession(sessionId: sessionId)
                }
                return try await client.revokeMeSessions(excludeCurrent: true)
            }
        )
    }
}
