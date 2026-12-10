// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
@testable import ThunderID
import XCTest
@testable import ThunderIDSwiftUI

/// Covers the active sessions list, built in and under a custom render, and the pieces that read a session.
@MainActor
final class ActiveSessionsComponentTests: XCTestCase {
    private let i18n = ThunderIDI18n(language: "en-US", storageKey: "active_sessions_component_tests_locale")

    private final class Captured<Value> {
        var value: Value?
    }

    private func render(_ view: some View) {
        let state = ThunderIDState(client: ThunderIDClient(), i18n: i18n)
        let renderer = ImageRenderer(
            content: view
                .environmentObject(i18n)
                .environmentObject(state)
                .frame(width: 400)
        )
        XCTAssertNotNil(renderer.cgImage)
    }

    private func session(_ id: String, isCurrent: Bool, logo: String? = nil) -> ManagedSession {
        ManagedSession(
            authenticatedAt: "2026-10-14T09:00:00Z",
            createdAt: "2026-10-14T09:00:00Z",
            id: id,
            isCurrent: isCurrent,
            lastActiveAt: "2026-10-14T09:05:00.123Z",
            lastActiveIp: "203.0.113.7",
            participants: [
                ManagedSessionParticipant(
                    appId: "app-1",
                    appLogoUrl: logo,
                    appName: "Quickstart",
                    firstJoinedAt: "2026-10-14T09:00:00Z",
                    lastActiveAt: "2026-10-14T09:05:00Z"
                )
            ],
            subjectId: "user-1",
            type: .sso,
            userAgent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/129.0.0.0 Safari/537.36"
        )
    }

    private func capture(
        _ sessions: [ManagedSession],
        totalResults: Int? = nil,
        onRevoke: ((String) -> Void)? = {  _ in },
        onRevokeOthers: (() -> Void)? = {}
    ) -> ActiveSessionsState? {
        let captured = Captured<ActiveSessionsState>()
        render(
            BaseActiveSessions(
                sessions: sessions,
                totalResults: totalResults,
                onRevoke: onRevoke,
                onRevokeOthers: onRevokeOthers
            ) { state in
                let _ = (captured.value = state)
                Text(state.sessions.first?.id ?? "")
            }
        )
        return captured.value
    }

    // MARK: - Strings

    func testEveryStringIsInTheBundle() {
        for key in SessionDefaultStrings.all.keys {
            XCTAssertNotNil(DefaultStrings.all[key], "Missing default string for key: \(key)")
        }
        XCTAssertEqual(SessionDefaultStrings.all.count, 22)
        XCTAssertEqual(DefaultStrings.strings(for: "fr-FR")?["user.sessions.current"], "Cet appareil")
        XCTAssertEqual(DefaultStrings.strings(for: "ja-JP")?["user.sessions.device"], "{os} の {browser}")
        for (key, text) in SessionDefaultStrings.all {
            XCTAssertFalse(text.contains("\u{2014}") || text.contains("--"), key)
        }
    }

    // MARK: - Built-in UI

    func testRendersTheSessionsEveryStateAndTheConnectedComponent() {
        let sessions = [session("a", isCurrent: false, logo: "https://cdn.example.com/a.png"), session("b", isCurrent: true)]

        render(BaseActiveSessions(sessions: sessions))
        render(BaseActiveSessions(sessions: sessions, cardLayout: true, onRevoke: { _ in }, onRevokeOthers: {}))
        render(BaseActiveSessions(sessions: sessions, onRevoke: { _ in }, revokingSessionId: "a"))
        render(BaseActiveSessions(sessions: sessions, title: "", onRevokeOthers: {}, isRevokingOthers: true))
        render(BaseActiveSessions(sessions: [], isLoading: true))
        render(BaseActiveSessions(sessions: []))
        render(BaseActiveSessions(sessions: [], error: "An error occurred while loading your sessions."))
        render(ActiveSessions(limit: 10))
        render(ActiveSessions(cardLayout: false))
    }

    func testRendersAnOpenSession() {
        render(
            ActiveSessionRow(
                i18n: i18n,
                session: session("a", isCurrent: false, logo: "javascript:alert(1)"),
                isExpanded: true,
                isRevoking: false,
                isBusy: false,
                onToggle: {},
                onRevoke: { _ in }
            )
        )
    }

    // MARK: - Custom render

    func testCustomRenderGetsTheCurrentSessionFirstAndTheActions() throws {
        let state = try XCTUnwrap(
            capture([session("a", isCurrent: false), session("b", isCurrent: true)], totalResults: 5)
        )

        XCTAssertEqual(state.sessions.map(\.id), ["b", "a"])
        XCTAssertEqual(state.totalResults, 5)
        XCTAssertNotNil(state.onRevoke)
        XCTAssertNotNil(state.onRevokeOthers)
    }

    func testRevokeAllOthersIsOfferedOnlyWhenThereAreOtherSessions() throws {
        XCTAssertNil(try XCTUnwrap(capture([session("b", isCurrent: true)])).onRevokeOthers)
        XCTAssertNil(
            try XCTUnwrap(capture([session("a", isCurrent: false), session("c", isCurrent: false)])).onRevokeOthers,
            "No session is known to be current, so revoking the others would revoke them all"
        )
        XCTAssertNil(try XCTUnwrap(capture([session("a", isCurrent: false), session("b", isCurrent: true)],
                                           onRevokeOthers: nil)).onRevokeOthers)
    }

    func testCustomRenderActionsCallBack() throws {
        var revoked: [String] = []
        var revokedOthers = 0
        let state = try XCTUnwrap(
            capture(
                [session("a", isCurrent: false), session("b", isCurrent: true)],
                onRevoke: { revoked.append($0) },
                onRevokeOthers: { revokedOthers += 1 }
            )
        )

        state.onRevoke?("a")
        state.onRevokeOthers?()

        XCTAssertEqual(revoked, ["a"])
        XCTAssertEqual(revokedOthers, 1)
    }

    // MARK: - Parts

    func testLoadsOnlyHTTPSLogos() {
        XCTAssertEqual(
            ActiveSessionParts.logoURL("https://cdn.example.com/a.png")?.absoluteString,
            "https://cdn.example.com/a.png"
        )
        XCTAssertNil(ActiveSessionParts.logoURL("http://cdn.example.com/a.png"))
        XCTAssertNil(ActiveSessionParts.logoURL("javascript:alert(1)"))
        XCTAssertNil(ActiveSessionParts.logoURL("data:image/png;base64,AAAA"))
        XCTAssertNil(ActiveSessionParts.logoURL(nil))
    }

    func testNamesAnApplicationWithoutALogoByItsInitials() {
        XCTAssertEqual(ActiveSessionParts.initials("Quickstart"), "Q")
        XCTAssertEqual(ActiveSessionParts.initials("my account app"), "MA")
        XCTAssertEqual(ActiveSessionParts.initials(""), "")
    }

    func testPicksAnIconForEachPlatform() {
        XCTAssertEqual(ActiveSessionParts.osSymbol("iOS"), "iphone")
        XCTAssertEqual(ActiveSessionParts.osSymbol("Android"), "iphone")
        XCTAssertEqual(ActiveSessionParts.osSymbol("macOS"), "laptopcomputer")
        XCTAssertEqual(ActiveSessionParts.osSymbol("Windows"), "desktopcomputer")
        XCTAssertEqual(ActiveSessionParts.osSymbol(nil), "desktopcomputer")
        XCTAssertEqual(ActiveSessionParts.browserSymbol("Safari"), "safari")
        XCTAssertEqual(ActiveSessionParts.browserSymbol("Chrome"), "globe")
        XCTAssertEqual(ActiveSessionParts.browserSymbol(nil), "globe")
    }

    func testFormatsTimesInTheActiveLocaleAndKeepsUnreadableText() {
        let formatted = ActiveSessionParts.dateTime("2026-10-14T09:05:00.123Z", locale: "en-US")
        XCTAssertEqual(formatted.count, 2, "\(formatted)")
        XCTAssertTrue(formatted[0].contains("2026"), formatted[0])
        XCTAssertFalse(formatted[1].contains("2026"), formatted[1])
        XCTAssertFalse(ActiveSessionParts.dateTime("2026-10-14T09:05:00Z", locale: "fr-FR").joined().contains("T09"))
        XCTAssertEqual(ActiveSessionParts.dateTime("not a date", locale: "en-US"), ["not a date"])
    }

    // MARK: - Revoke queue

    func testRevokesStartedWhileOneRunsWaitInCallOrderAndRepeatsAreDropped() {
        var queue = SessionRevokeQueue()

        XCTAssertEqual(queue.add(.session("a")), .session("a"))
        XCTAssertNil(queue.add(.session("b")))
        XCTAssertNil(queue.add(.others))
        XCTAssertNil(queue.add(.session("a")))
        XCTAssertNil(queue.add(.session("b")))
        XCTAssertEqual(queue.current, .session("a"))

        XCTAssertEqual(queue.finish(), .session("b"))
        XCTAssertEqual(queue.current, .session("b"))
        XCTAssertEqual(queue.finish(), .others)
        XCTAssertNil(queue.finish())
        XCTAssertNil(queue.current)

        XCTAssertEqual(queue.add(.session("a")), .session("a"), "a revoke after the queue drains starts at once")
    }
}
