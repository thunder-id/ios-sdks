// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import ThunderID

/// What ``BaseActiveSessions`` hands its `content` closure, so the sessions can be shown with any UI.
public struct ActiveSessionsState {
    /// The sessions, the current one first.
    public let sessions: [ManagedSession]
    /// How many sessions the user has in all, not only the listed page.
    public let totalResults: Int
    public let isLoading: Bool
    /// A translated message, such as a failed load or revoke, or `nil` when there is nothing to report.
    public let error: String?
    /// Revokes one session. `nil` when not allowed. Offer it for every session but the current one, and ask
    /// for confirmation first.
    public let onRevoke: ((String) -> Void)?
    /// Revokes every session but the current one. `nil` when not allowed, or when there is no other session.
    /// Ask for confirmation first.
    public let onRevokeOthers: (() -> Void)?
    /// The session whose revoke is in flight.
    public let revokingSessionId: String?
    public let isRevokingOthers: Bool
}

/// The signed-in user's sessions, rendered from the data it is given. Each session is a row naming its
/// device, which opens to show its IP address, when it signed in and was last active, and its applications.
/// With `onRevoke`, an opened session other than the current one can be revoked, and with `onRevokeOthers`
/// all of them at once, after a confirmation. ``ActiveSessions`` loads the data for you.
public struct BaseActiveSessions<Content: View>: View {
    @EnvironmentObject private var i18n: ThunderIDI18n
    let sessions: [ManagedSession]
    let totalResults: Int?
    let isLoading: Bool
    let error: String?
    let title: String?
    let cardLayout: Bool
    let onRevoke: ((String) -> Void)?
    let onRevokeOthers: (() -> Void)?
    let revokingSessionId: String?
    let isRevokingOthers: Bool
    let content: ((ActiveSessionsState) -> Content)?
    /// The session whose details are open. One at a time, so a long list stays short.
    @State private var expandedId: String?

    init(
        sessions: [ManagedSession],
        totalResults: Int? = nil,
        isLoading: Bool = false,
        error: String? = nil,
        title: String? = nil,
        cardLayout: Bool = false,
        onRevoke: ((String) -> Void)? = nil,
        onRevokeOthers: (() -> Void)? = nil,
        revokingSessionId: String? = nil,
        isRevokingOthers: Bool = false,
        renderContent: ((ActiveSessionsState) -> Content)?
    ) {
        self.sessions = sessions
        self.totalResults = totalResults
        self.isLoading = isLoading
        self.error = error
        self.title = title
        self.cardLayout = cardLayout
        self.onRevoke = onRevoke
        self.onRevokeOthers = onRevokeOthers
        self.revokingSessionId = revokingSessionId
        self.isRevokingOthers = isRevokingOthers
        self.content = renderContent
    }

    /// - Parameter title: Overrides the "Active sessions" heading. Pass an empty string to omit it.
    /// - Parameter content: Renders custom UI in place of the built-in list, from the sessions, the loading and
    ///   error state, and the revoke actions when they are allowed.
    public init(
        sessions: [ManagedSession],
        totalResults: Int? = nil,
        isLoading: Bool = false,
        error: String? = nil,
        title: String? = nil,
        cardLayout: Bool = false,
        onRevoke: ((String) -> Void)? = nil,
        onRevokeOthers: (() -> Void)? = nil,
        revokingSessionId: String? = nil,
        isRevokingOthers: Bool = false,
        @ViewBuilder content: @escaping (ActiveSessionsState) -> Content
    ) {
        self.init(
            sessions: sessions,
            totalResults: totalResults,
            isLoading: isLoading,
            error: error,
            title: title,
            cardLayout: cardLayout,
            onRevoke: onRevoke,
            onRevokeOthers: onRevokeOthers,
            revokingSessionId: revokingSessionId,
            isRevokingOthers: isRevokingOthers,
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

    private var description: SessionListDescription {
        describeSessionList(sessions, totalResults: totalResults, translate: i18n.resolve)
    }

    private var isBusy: Bool { isRevokingOthers || revokingSessionId != nil }

    var renderState: ActiveSessionsState {
        let description = description
        return ActiveSessionsState(
            sessions: description.sessions,
            totalResults: description.totalResults,
            isLoading: isLoading,
            error: error,
            onRevoke: onRevoke,
            onRevokeOthers: description.hasOtherSessions ? onRevokeOthers : nil,
            revokingSessionId: revokingSessionId,
            isRevokingOthers: isRevokingOthers
        )
    }

    private var defaultBody: some View {
        let description = description
        let heading = title ?? i18n.resolve("user.sessions.heading")
        return AdminSection(
            identifier: "active-sessions",
            title: heading.isEmpty ? nil : heading,
            description: description.summary,
            actions: {
                if let onRevokeOthers, description.hasOtherSessions {
                    SessionConfirmButton(
                        i18n: i18n,
                        title: i18n.resolve("user.sessions.revoke_others"),
                        confirmText: i18n.resolve("user.sessions.revoke_others.confirm"),
                        isLoading: isRevokingOthers,
                        isDisabled: isBusy,
                        identifier: "active-sessions-revoke-others",
                        onConfirm: onRevokeOthers
                    )
                }
            },
            content: {
                if let error {
                    AdminErrorBanner(message: error)
                }
                if isLoading && sessions.isEmpty {
                    AdminLoadingRow(label: i18n.resolve("user.sessions.heading"))
                } else if sessions.isEmpty && error == nil {
                    Text(i18n.resolve("user.sessions.empty"))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .accessibilityIdentifier("active-sessions-empty")
                }
                list(description.sessions)
            }
        )
    }

    private func list(_ ordered: [ManagedSession]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(ordered.enumerated()), id: \.element.id) { index, session in
                if index > 0 {
                    Divider()
                }
                ActiveSessionRow(
                    i18n: i18n,
                    session: session,
                    isExpanded: expandedId == session.id,
                    isRevoking: revokingSessionId == session.id,
                    isBusy: isBusy,
                    onToggle: { expandedId = expandedId == session.id ? nil : session.id },
                    onRevoke: onRevoke
                )
            }
        }
    }
}

public extension BaseActiveSessions where Content == EmptyView {
    /// - Parameter title: Overrides the "Active sessions" heading. Pass an empty string to omit it.
    init(
        sessions: [ManagedSession],
        totalResults: Int? = nil,
        isLoading: Bool = false,
        error: String? = nil,
        title: String? = nil,
        cardLayout: Bool = false,
        onRevoke: ((String) -> Void)? = nil,
        onRevokeOthers: (() -> Void)? = nil,
        revokingSessionId: String? = nil,
        isRevokingOthers: Bool = false
    ) {
        self.init(
            sessions: sessions,
            totalResults: totalResults,
            isLoading: isLoading,
            error: error,
            title: title,
            cardLayout: cardLayout,
            onRevoke: onRevoke,
            onRevokeOthers: onRevokeOthers,
            revokingSessionId: revokingSessionId,
            isRevokingOthers: isRevokingOthers,
            renderContent: nil
        )
    }
}

/// The signed-in user's active sessions through `/users/me/sessions`, with the device, the IP address, when
/// each signed in and was last active, and the applications it reaches. The user can revoke any session but
/// the current one, or every other one at once, after confirming; the list is fetched again after a revoke.
/// `limit` caps how many sessions are listed (the server's page size by default). Sessions beyond it can
/// still be revoked with "Revoke all others".
public struct ActiveSessions<Content: View>: View {
    @EnvironmentObject private var thunderState: ThunderIDState
    let limit: Int?
    let title: String?
    let cardLayout: Bool
    let content: ((ActiveSessionsState) -> Content)?

    init(
        limit: Int? = nil,
        title: String? = nil,
        cardLayout: Bool = true,
        renderContent: ((ActiveSessionsState) -> Content)?
    ) {
        self.limit = limit
        self.title = title
        self.cardLayout = cardLayout
        self.content = renderContent
    }

    /// - Parameter content: Renders custom UI in place of the built-in list. See ``BaseActiveSessions``.
    public init(
        limit: Int? = nil,
        title: String? = nil,
        cardLayout: Bool = true,
        @ViewBuilder content: @escaping (ActiveSessionsState) -> Content
    ) {
        self.init(limit: limit, title: title, cardLayout: cardLayout, renderContent: content)
    }

    public var body: some View {
        ActiveSessionsHost(state: thunderState, props: self)
            .id(limit)
    }
}

public extension ActiveSessions where Content == EmptyView {
    init(limit: Int? = nil, title: String? = nil, cardLayout: Bool = true) {
        self.init(limit: limit, title: title, cardLayout: cardLayout, renderContent: nil)
    }
}

/// What a revoke in flight targets.
enum SessionRevokeTarget: Equatable {
    case session(String)
    case others
}

/// Revokes run one at a time in call order; a repeat of the running or a waiting one is dropped.
struct SessionRevokeQueue {
    private(set) var current: SessionRevokeTarget?
    private var waiting: [SessionRevokeTarget] = []

    /// Adds a revoke and returns it when it should start now; it waits instead while another runs.
    mutating func add(_ target: SessionRevokeTarget) -> SessionRevokeTarget? {
        guard current != target, !waiting.contains(target) else { return nil }
        guard current == nil else {
            waiting.append(target)
            return nil
        }
        current = target
        return target
    }

    /// Ends the revoke in flight and returns the next one to start, if any.
    mutating func finish() -> SessionRevokeTarget? {
        current = waiting.isEmpty ? nil : waiting.removeFirst()
        return current
    }
}

private struct ActiveSessionsHost<Content: View>: View {
    @EnvironmentObject private var i18n: ThunderIDI18n
    @StateObject private var list: ResourceQuery<ManagedSessionListResponse>
    @StateObject private var revoke: ResourceMutation<String?, ManagedSessionRevocationResponse>
    @State private var queue = SessionRevokeQueue()
    let props: ActiveSessions<Content>

    init(state: ThunderIDState, props: ActiveSessions<Content>) {
        _list = StateObject(wrappedValue: state.meSessionsQuery(limit: props.limit))
        _revoke = StateObject(wrappedValue: state.revokeMeSessionMutation())
        self.props = props
    }

    var body: some View {
        BaseActiveSessions(
            sessions: list.data?.sessions ?? [],
            totalResults: list.data?.totalResults,
            isLoading: list.isLoading,
            error: i18n.managementErrorMessage(revoke.error, fallbackKey: "user.sessions.revoke.error")
                ?? i18n.managementErrorMessage(list.error, fallbackKey: "user.sessions.load.error"),
            title: props.title,
            cardLayout: props.cardLayout,
            onRevoke: { run(.session($0)) },
            onRevokeOthers: { run(.others) },
            revokingSessionId: queue.current.flatMap(Self.sessionId),
            isRevokingOthers: queue.current == .others,
            renderContent: props.content
        )
        .task { await list.refetch() }
    }

    private static func sessionId(_ target: SessionRevokeTarget) -> String? {
        if case .session(let id) = target { return id }
        return nil
    }

    private func run(_ next: SessionRevokeTarget) {
        if let start = queue.add(next) { perform(start) }
    }

    private func perform(_ target: SessionRevokeTarget) {
        Task {
            await revoke.mutate(Self.sessionId(target))
            if let next = queue.finish() { perform(next) }
        }
    }
}
