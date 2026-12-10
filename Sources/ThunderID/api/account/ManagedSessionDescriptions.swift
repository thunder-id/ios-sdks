// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Translates a key with its `{placeholder}` values, such as a ThunderIDSwiftUI `ThunderIDI18n`'s resolver.
public typealias SessionTranslate = (_ key: String, _ params: [String: String]) -> String

/// The browser and operating system a User-Agent names, or the operating system and device a mobile SDK's
/// names. A part the string does not reveal is `nil`.
public struct UserAgentDescription: Equatable {
    public let browser: String?
    public let device: String?
    public let os: String? // swiftlint:disable:this identifier_name

    public init(
        browser: String? = nil,
        device: String? = nil,
        os: String? = nil // swiftlint:disable:this identifier_name
    ) {
        self.browser = browser
        self.device = device
        self.os = os
    }
}

/// What a session list shows, worked out the same way by every SDK's `ActiveSessions`.
public struct SessionListDescription: Equatable {
    /// Whether there are sessions to revoke with "revoke all others": some session other than the current
    /// one, while the current one is listed or is on another page. The server keeps the current session.
    public let hasOtherSessions: Bool
    /// The sessions, the current one first and the rest in the server's order, most recently active first.
    public let sessions: [ManagedSession]
    /// The line under the heading, already translated. `nil` for a lone session that is not this device,
    /// since "your only active session" would be wrong there.
    public let summary: String?
    /// How many sessions the user has in all, not only the listed page.
    public let totalResults: Int
}

private enum UserAgentPatterns {
    // The User-Agent the mobile SDKs send: `ThunderID-Android/1.4.0 (Android 14; Google Pixel 8)`, or the
    // iOS equivalent. The first word of the comment is the operating system, the part after `;` the device.
    static let nativeSDK = #"\bThunderID-(?:Android|iOS)/\S*\s*\((\w+)[^;)]*(?:;\s*([^)]+))?\)"#

    // Checked in order: several browsers also carry the tokens of the ones they derive from, so Edge, Opera
    // and Samsung Internet come before Chrome, and Chrome before Safari.
    static let browsers: [(pattern: String, name: String)] = [
        (#"\bEdg(?:e|A|iOS)?/"#, "Edge"),
        (#"\b(?:OPR|Opera)/"#, "Opera"),
        (#"\bSamsungBrowser/"#, "Samsung Internet"),
        (#"\b(?:Firefox|FxiOS)/"#, "Firefox"),
        (#"\b(?:Chrome|CriOS)/"#, "Chrome"),
        (#"\bVersion/[\d.]+.*\bSafari/"#, "Safari")
    ]

    static let operatingSystems: [(pattern: String, name: String)] = [
        (#"\bWindows\b"#, "Windows"),
        (#"\b(?:iPhone|iPad|iPod)\b"#, "iOS"),
        (#"\bAndroid\b"#, "Android"),
        (#"\bCrOS\b"#, "ChromeOS"),
        (#"\bMac OS X\b|\bMacintosh\b"#, "macOS"),
        (#"\bLinux\b"#, "Linux")
    ]

    static func firstMatch(_ userAgent: String, _ patterns: [(pattern: String, name: String)]) -> String? {
        patterns.first { userAgent.range(of: $0.pattern, options: .regularExpression) != nil }?.name
    }

    /// The operating system and device of a mobile SDK's User-Agent, or `nil` when it is not one.
    static func native(_ userAgent: String) -> UserAgentDescription? {
        guard let regex = try? NSRegularExpression(pattern: nativeSDK),
              let match = regex.firstMatch(in: userAgent, range: NSRange(userAgent.startIndex..., in: userAgent)),
              let osRange = Range(match.range(at: 1), in: userAgent) else {
            return nil
        }
        let device = Range(match.range(at: 2), in: userAgent)
            .map { userAgent[$0].trimmingCharacters(in: .whitespaces) }
            .flatMap { $0.isEmpty ? nil : $0 }
        return UserAgentDescription(device: device, os: String(userAgent[osRange]))
    }
}

/// Reads the browser and operating system from a User-Agent, or the device from a mobile SDK's, for showing
/// a session as, for example, "Chrome on macOS". It recognizes the common browsers only, and is for display,
/// never for decisions.
public func describeUserAgent(_ userAgent: String?) -> UserAgentDescription {
    guard let userAgent, !userAgent.isEmpty else { return UserAgentDescription() }
    if let native = UserAgentPatterns.native(userAgent) {
        return native
    }
    return UserAgentDescription(
        browser: UserAgentPatterns.firstMatch(userAgent, UserAgentPatterns.browsers),
        os: UserAgentPatterns.firstMatch(userAgent, UserAgentPatterns.operatingSystems)
    )
}

/// Names the device a session was created on from its User-Agent, such as "Chrome on Windows", as plain text.
/// A mobile SDK's User-Agent names no browser, so the session's first application stands in for one.
/// `translate` resolves `user.sessions.device` and `user.sessions.unknown_device`.
public func getSessionDeviceName(_ session: ManagedSession, translate: SessionTranslate) -> String {
    let description = describeUserAgent(session.userAgent)
    let client = description.browser ?? session.participants.first?.appName
    let place = description.device ?? description.os
    if let client, let place {
        return translate("user.sessions.device", ["browser": client, "os": place])
    }
    return client ?? place ?? translate("user.sessions.unknown_device", [:])
}

/// The IP address to show for a session: where it was last used, or where it signed in when no later use was
/// recorded. `nil` when the server recorded none.
public func getSessionIp(_ session: ManagedSession) -> String? {
    session.lastActiveIp ?? session.creationIp
}

/// Describes a page of the signed-in user's sessions for display: their order, the summary line and whether
/// revoking every other session applies. `totalResults` is how many sessions the user has in all, when
/// `sessions` is one page of them, and defaults to their number. `translate` resolves
/// `user.sessions.summary` and `user.sessions.summary.only`.
public func describeSessionList(
    _ sessions: [ManagedSession],
    totalResults: Int? = nil,
    translate: SessionTranslate
) -> SessionListDescription {
    let total = totalResults ?? sessions.count
    let currentListed = sessions.contains { $0.isCurrent == true }
    var summary: String?
    if total > 1 {
        summary = translate("user.sessions.summary", ["count": String(total)])
    } else if sessions.first?.isCurrent == true {
        summary = translate("user.sessions.summary.only", [:])
    }
    // A stable partition: the current session first, the rest in the server's order.
    let ordered = sessions.filter { $0.isCurrent == true } + sessions.filter { $0.isCurrent != true }
    return SessionListDescription(
        hasOtherSessions: sessions.contains { $0.isCurrent != true } && (currentListed || total > sessions.count),
        sessions: ordered,
        summary: summary,
        totalResults: total
    )
}
