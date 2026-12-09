// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import ThunderIDSwiftUI

/// The active sessions stories: the list on sample sessions in each state, the connected component on the
/// signed-in user's own sessions, and a custom render drawn with plain SwiftUI.
extension ExplorerCatalog {
    static let activeSessions: [ComponentSpec] = [
        ComponentSpec(
            id: "activeSessions",
            name: "ActiveSessions",
            group: "User",
            defaults: ["source": "sample", "state": "data", "render": "built-in", "cardLayout": "true"],
            controls: [
                StoryControl(name: "source", kind: .options(["sample", "live"])),
                StoryControl(name: "state", kind: .options(["data", "loading", "empty", "error"])),
                StoryControl(name: "render", kind: .options(["built-in", "custom"])),
                StoryControl(name: "cardLayout", kind: .bool)
            ],
            stories: [
                Story(id: "sample", name: "Sample", preset: ["source": "sample", "state": "data"]),
                Story(id: "empty", name: "Empty", preset: ["source": "sample", "state": "empty"]),
                Story(id: "error", name: "Error", preset: ["source": "sample", "state": "error"]),
                Story(id: "live", name: "Signed-in user", preset: ["source": "live", "render": "built-in"]),
                Story(id: "custom", name: "Custom rendering", preset: ["source": "sample", "render": "custom"])
            ],
            isTall: true
        ) { values in
            let card = values.flag("cardLayout") ? "" : "cardLayout: false"
            guard values.text("render") == "custom" else { return "ActiveSessions(\(card))" }
            return """
            ActiveSessions(\(card)) { list in
                ForEach(list.sessions) { session in
                    Text(session.userAgent ?? session.id)
                }
            }
            """
        }
    ]
}

/// Sample sessions for the sample stories: this device and a laptop.
enum ActiveSessionSamples {
    static let sessions: [ManagedSession] = decode("""
    [
      {"id": "sess-phone", "subjectId": "usr-liam", "type": "SSO", "isCurrent": true,
       "createdAt": "2026-12-07T18:00:00Z", "authenticatedAt": "2026-12-07T18:00:00Z",
       "lastActiveAt": "2026-12-08T10:15:00Z", "lastActiveIp": "198.51.100.24",
       "userAgent": "ThunderID-iOS/1.20.0 (iOS 18; iPhone 16)",
       "participants": [{"appId": "app-quickstart", "appName": "Quickstart",
         "firstJoinedAt": "2026-12-07T18:00:00Z", "lastActiveAt": "2026-12-08T10:15:00Z"}]},
      {"id": "sess-laptop", "subjectId": "usr-liam", "type": "SSO",
       "createdAt": "2026-12-01T08:00:00Z", "authenticatedAt": "2026-12-01T08:00:00Z",
       "lastActiveAt": "2026-12-08T09:30:00Z", "lastActiveIp": "203.0.113.7",
       "userAgent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/129.0.0.0 Safari/537.36",
       "participants": [
         {"appId": "app-console", "appName": "Console",
          "firstJoinedAt": "2026-12-01T08:00:00Z", "lastActiveAt": "2026-12-08T09:30:00Z"},
         {"appId": "app-myaccount", "appName": "My Account",
          "firstJoinedAt": "2026-12-02T11:00:00Z", "lastActiveAt": "2026-12-06T16:45:00Z"}]}
    ]
    """)

    private static func decode<Value: Decodable>(_ json: String) -> Value {
        do {
            return try JSONDecoder().decode(Value.self, from: Data(json.utf8))
        } catch {
            fatalError("Invalid session sample for \(Value.self): \(error)")
        }
    }
}

struct ActiveSessionsPreview: View {
    @EnvironmentObject private var state: ThunderIDState
    let values: PropValues
    let onEvent: (String) -> Void

    var body: some View {
        if values.isLive && !state.isSignedIn {
            PreviewHint(text: "Sign in to show the signed-in user's own sessions.")
        } else if values.isLive && isCustom {
            ActiveSessions(cardLayout: cardLayout) { CustomActiveSessions(list: $0) }
        } else if values.isLive {
            ActiveSessions(cardLayout: cardLayout)
        } else {
            // The sample data and state flags are the same for both renders; loading has no sessions yet.
            let sessions = values.isSampleEmpty || values.isSampleLoading ? [] : ActiveSessionSamples.sessions
            let error = values.isSampleEmpty ? nil : values.sampleError.map { _ in "Could not load your sessions." }
            if isCustom {
                BaseActiveSessions(
                    sessions: sessions,
                    isLoading: values.isSampleLoading,
                    error: error,
                    cardLayout: cardLayout,
                    onRevoke: { onEvent("onRevoke: \($0)") },
                    onRevokeOthers: { onEvent("onRevokeOthers") },
                    content: { CustomActiveSessions(list: $0) }
                )
            } else {
                BaseActiveSessions(
                    sessions: sessions,
                    isLoading: values.isSampleLoading,
                    error: error,
                    cardLayout: cardLayout,
                    onRevoke: { onEvent("onRevoke: \($0)") },
                    onRevokeOthers: { onEvent("onRevokeOthers") }
                )
            }
        }
    }

    private var isCustom: Bool { values.text("render") == "custom" }
    private var cardLayout: Bool { values.flag("cardLayout") }
}

/// A custom render of the list: each session as a row with its browser and system, and sign-out links. A
/// custom render owns the confirmation, so each sign-out asks first.
private struct CustomActiveSessions: View {
    let list: ActiveSessionsState
    @State private var confirming: ManagedSession?
    @State private var confirmingOthers = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if list.isLoading {
                ProgressView()
            } else if let error = list.error {
                Text(error).foregroundColor(.red)
            } else if list.sessions.isEmpty {
                Text("No sessions").foregroundColor(.secondary)
            }
            ForEach(list.sessions) { session in
                HStack {
                    Text(label(for: session))
                    if session.isCurrent == true {
                        Text("current").font(.caption).foregroundColor(.green)
                    }
                    Spacer()
                    if list.onRevoke != nil, session.isCurrent != true {
                        Button("Sign out", role: .destructive) { confirming = session }
                    }
                }
            }
            if let onRevokeOthers = list.onRevokeOthers {
                Button("Sign out everywhere else") { confirmingOthers = true }
                    .confirmationDialog("Sign out every other session?", isPresented: $confirmingOthers) {
                        Button("Sign out others", role: .destructive, action: onRevokeOthers)
                    }
            }
        }
        .confirmationDialog(
            "Sign out this session?",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            presenting: confirming
        ) { session in
            Button("Sign out", role: .destructive) { list.onRevoke?(session.id) }
        }
    }

    private func label(for session: ManagedSession) -> String {
        let agent = describeUserAgent(session.userAgent)
        return [agent.browser ?? agent.device, agent.os].compactMap { $0 }.joined(separator: " · ")
    }
}

extension CapabilityCatalog {
    /// The signed-in user's own sessions.
    static let activeSessionsCapability = Capability(
        id: .activeSessions,
        name: "Active sessions",
        api: "getMeSessions(limit:offset:)",
        mode: .automatic
    )
}

extension CheckContext {
    static let activeSessionRunners: [CapabilityID: Runner] = [
        .activeSessions: { try await $0.activeSessions() }
    ]

    /// Lists the signed-in user's sessions without revoking any.
    func activeSessions() async throws -> String {
        try await requireSignedIn()
        let page = try await client.getMeSessions(limit: 20)
        log.record("me-sessions:loaded", "count=\(page.totalResults)", kind: .success)
        let listed = page.sessions.contains { $0.isCurrent == true }
        let current = listed ? "the current one is listed" : "no current session on this page"
        return "\(page.totalResults) active sessions; \(current)"
    }
}
