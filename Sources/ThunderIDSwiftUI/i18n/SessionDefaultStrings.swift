// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// English default strings for the active sessions components (`user.sessions.*`). The keys and text match the
/// JavaScript SDK's translations.
enum SessionDefaultStrings {
    static let all: [String: String] = [
        "user.sessions.heading": "Active sessions",
        "user.sessions.summary": "{count} active sessions · revoke any you don’t recognize",
        "user.sessions.summary.only": "This is your only active session",
        "user.sessions.current": "This device",
        "user.sessions.ip": "IP address",
        "user.sessions.signed_in": "Signed in",
        "user.sessions.unknown": "Unknown",
        "user.sessions.device": "{browser} on {os}",
        "user.sessions.unknown_device": "Unknown device",
        "user.sessions.last_active": "Last active",
        "user.sessions.applications": "Applications",
        "user.sessions.applications.scroll_left": "Scroll applications left",
        "user.sessions.applications.scroll_right": "Scroll applications right",
        "user.sessions.revoke": "Revoke",
        "user.sessions.revoke_session": "Revoke session",
        "user.sessions.revoke_others": "Revoke all others",
        "user.sessions.revoke_others.confirm": "Revoke all other sessions? You’ll stay signed in here.",
        "user.sessions.revoke.confirm": "Revoke the session on {device}?",
        "user.sessions.cancel": "Cancel",
        "user.sessions.empty": "No active sessions.",
        "user.sessions.load.error": "An error occurred while loading your sessions. Please try again.",
        "user.sessions.revoke.error": "An error occurred while revoking the session. Please try again."
    ]
}
