// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import ThunderID

/// The pieces of ``BaseActiveSessions`` that read a session.
enum ActiveSessionParts {
    /// The SF Symbol for the operating system ``describeUserAgent(_:)`` names.
    static func osSymbol(_ name: String?) -> String {
        switch name {
        case "iOS", "Android": return "iphone"
        case "macOS": return "laptopcomputer"
        default: return "desktopcomputer"
        }
    }

    /// The SF Symbol for the browser ``describeUserAgent(_:)`` names: a compass for Safari, otherwise a globe.
    static func browserSymbol(_ browser: String?) -> String {
        browser == "Safari" ? "safari" : "globe"
    }

    /// A logo URL from the server, only when it uses HTTPS.
    static func logoURL(_ text: String?) -> URL? {
        guard let text, let url = URL(string: text), url.scheme?.lowercased() == "https", url.host != nil else {
            return nil
        }
        return url
    }

    /// Up to two initials of a name, for an application without a logo.
    static func initials(_ name: String) -> String {
        name.split { $0.isWhitespace }
            .prefix(2)
            .compactMap(\.first)
            .map { String($0).uppercased() }
            .joined()
    }

    /// An RFC 3339 timestamp as a medium date and a short time in `locale`, a line each as the Web SDKs show it,
    /// or the text as given when it does not parse.
    static func dateTime(_ text: String, locale: String) -> [String] {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = parser.date(from: text) ?? ISO8601DateFormatter().date(from: text) else { return [text] }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale)
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        let day = formatter.string(from: date)
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return [day, formatter.string(from: date)]
    }
}

/// A destructive action that asks for confirmation, with the session strings.
struct SessionConfirmButton: View {
    let i18n: ThunderIDI18n
    let title: String
    let confirmText: String
    let isLoading: Bool
    let isDisabled: Bool
    let identifier: String
    let onConfirm: () -> Void
    @State private var isConfirming = false

    var body: some View {
        Button(role: .destructive) { isConfirming = true } label: {
            if isLoading {
                ProgressView()
            } else {
                Text(title)
            }
        }
        .disabled(isDisabled)
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
        .alert(confirmText, isPresented: $isConfirming) {
            Button(i18n.resolve("user.sessions.cancel"), role: .cancel) {}
            Button(i18n.resolve("user.sessions.revoke"), role: .destructive, action: onConfirm)
                .accessibilityIdentifier("\(identifier)-confirm")
        }
    }
}

/// One session: a row naming its device, which opens to show its IP address, when it signed in and was last
/// active, its applications, and the revoke action.
struct ActiveSessionRow: View {
    let i18n: ThunderIDI18n
    let session: ManagedSession
    let isExpanded: Bool
    let isRevoking: Bool
    let isBusy: Bool
    let onToggle: () -> Void
    let onRevoke: ((String) -> Void)?

    private var device: String { getSessionDeviceName(session, translate: i18n.resolve) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if isExpanded {
                details
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("active-sessions-session-\(session.id)")
    }

    private var header: some View {
        let userAgent = describeUserAgent(session.userAgent)
        return Button(action: onToggle) {
            HStack(spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    Image(systemName: ActiveSessionParts.osSymbol(userAgent.os))
                        .font(.title3)
                        .frame(width: 28, height: 28)
                    Image(systemName: ActiveSessionParts.browserSymbol(userAgent.browser))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(device)
                        .font(.body.weight(.semibold))
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.leading)
                    if session.isCurrent == true {
                        Text(i18n.resolve("user.sessions.current"))
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                            .accessibilityIdentifier("active-sessions-current")
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.down")
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .foregroundColor(.secondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isExpanded ? .isSelected : [])
        .accessibilityIdentifier("active-sessions-toggle-\(session.id)")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            SessionDetailList(items: [
                (i18n.resolve("user.sessions.ip"), [getSessionIp(session) ?? i18n.resolve("user.sessions.unknown")]),
                (
                    i18n.resolve("user.sessions.signed_in"),
                    ActiveSessionParts.dateTime(session.authenticatedAt, locale: i18n.activeLocale)
                ),
                (
                    i18n.resolve("user.sessions.last_active"),
                    ActiveSessionParts.dateTime(session.lastActiveAt, locale: i18n.activeLocale)
                )
            ])
            VStack(alignment: .leading, spacing: 6) {
                Text(i18n.resolve("user.sessions.applications"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                if session.participants.isEmpty {
                    Text(i18n.resolve("user.sessions.unknown")).font(.subheadline)
                } else {
                    SessionAppsStrip(
                        label: i18n.resolve("user.sessions.applications"),
                        participants: session.participants
                    )
                }
            }
            if let onRevoke, session.isCurrent != true {
                SessionConfirmButton(
                    i18n: i18n,
                    title: i18n.resolve("user.sessions.revoke_session"),
                    confirmText: i18n.resolve("user.sessions.revoke.confirm", ["device": device]),
                    isLoading: isRevoking,
                    isDisabled: isBusy,
                    identifier: "active-sessions-revoke-\(session.id)"
                ) { onRevoke(session.id) }
            }
        }
        .padding(.leading, 38)
    }
}

/// A session's details as label and value rows, where a value can take a line per part, such as a time under
/// its date, so it is not cut off on a narrow screen.
struct SessionDetailList: View {
    let items: [(label: String, lines: [String])]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline) {
                    Text(item.label).foregroundColor(.secondary)
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        ForEach(Array(item.lines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                        }
                    }
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// The applications of a session, as a row of icons that scrolls sideways when they do not fit.
struct SessionAppsStrip: View {
    let label: String
    let participants: [ManagedSessionParticipant]

    private static let iconSize: CGFloat = 28

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(participants, id: \.appId) { participant in
                    icon(participant)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func icon(_ participant: ManagedSessionParticipant) -> some View {
        let name = participant.appName ?? participant.appId
        return Group {
            if let url = ActiveSessionParts.logoURL(participant.appLogoUrl) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    initials(name)
                }
            } else {
                initials(name)
            }
        }
        .frame(width: Self.iconSize, height: Self.iconSize)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .help(name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
    }

    private func initials(_ name: String) -> some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color.accentColor.opacity(0.15))
            .overlay(
                Text(ActiveSessionParts.initials(name))
                    .font(.system(size: Self.iconSize * 0.4, weight: .semibold))
            )
    }
}
