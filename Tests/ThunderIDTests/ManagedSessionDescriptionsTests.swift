// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import ThunderID
import XCTest

/// Covers the helpers that describe a session for display, with the same cases as the JavaScript SDK.
final class ManagedSessionDescriptionsTests: XCTestCase {
    /// Echoes the key, and the parameters in name order when there are any.
    private let translate: SessionTranslate = { key, params in
        params.isEmpty ? key : "\(key) " + params.keys.sorted().map { "\($0)=\(params[$0]!)" }.joined(separator: ",")
    }

    private let app = ManagedSessionParticipant(appId: "app-1", appName: "Quickstart", firstJoinedAt: "", lastActiveAt: "")

    private func session(
        _ id: String = "s",
        isCurrent: Bool? = nil,
        userAgent: String? = nil,
        participants: [ManagedSessionParticipant] = [],
        creationIp: String? = nil,
        lastActiveIp: String? = nil
    ) -> ManagedSession {
        ManagedSession(
            authenticatedAt: "",
            createdAt: "",
            creationIp: creationIp,
            id: id,
            isCurrent: isCurrent,
            lastActiveAt: "",
            lastActiveIp: lastActiveIp,
            participants: participants,
            subjectId: "user-1",
            type: .sso,
            userAgent: userAgent
        )
    }

    // MARK: - describeUserAgent

    func testRecognizesBrowsersOperatingSystemsAndTheMobileSDKs() {
        let cases: [(String, String, UserAgentDescription)] = [
            (
                "Chrome on macOS",
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) "
                    + "Chrome/129.0.0.0 Safari/537.36",
                UserAgentDescription(browser: "Chrome", os: "macOS")
            ),
            (
                "Edge on Windows",
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) "
                    + "Chrome/129.0.0.0 Safari/537.36 Edg/129.0.0.0",
                UserAgentDescription(browser: "Edge", os: "Windows")
            ),
            (
                "Safari on iOS",
                "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) "
                    + "Version/18.0 Mobile/15E148 Safari/604.1",
                UserAgentDescription(browser: "Safari", os: "iOS")
            ),
            (
                "Firefox on Android",
                "Mozilla/5.0 (Android 14; Mobile; rv:131.0) Gecko/131.0 Firefox/131.0",
                UserAgentDescription(browser: "Firefox", os: "Android")
            ),
            (
                "the Android SDK",
                "ThunderID-Android/1.4.0 (Android 11; Redmi Note 8 Pro)",
                UserAgentDescription(device: "Redmi Note 8 Pro", os: "Android")
            ),
            (
                "the iOS SDK",
                "ThunderID-iOS/1.4.0 (iOS 15.8; iPhone 7)",
                UserAgentDescription(device: "iPhone 7", os: "iOS")
            ),
            ("a mobile SDK without a device", "ThunderID-iOS/1.4.0 (iOS 15.8)", UserAgentDescription(os: "iOS")),
            ("an unrecognized client", "curl/8.7.1", UserAgentDescription())
        ]
        for (name, userAgent, expected) in cases {
            XCTAssertEqual(describeUserAgent(userAgent), expected, name)
        }
    }

    func testReturnsNothingForAMissingUserAgent() {
        XCTAssertEqual(describeUserAgent(nil), UserAgentDescription())
        XCTAssertEqual(describeUserAgent(""), UserAgentDescription())
    }

    // MARK: - getSessionDeviceName

    func testNamesTheBrowserAndTheOperatingSystem() {
        let userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) "
            + "Chrome/129.0.0.0 Safari/537.36"

        XCTAssertEqual(
            getSessionDeviceName(session(userAgent: userAgent, participants: [app]), translate: translate),
            "user.sessions.device browser=Chrome,os=Windows"
        )
    }

    func testPutsTheFirstApplicationInPlaceOfTheBrowserAMobileSDKDoesNotName() {
        let mobile = session(userAgent: "ThunderID-Android/1.4.0 (Android 14; Google Pixel 8)", participants: [app])

        XCTAssertEqual(
            getSessionDeviceName(mobile, translate: translate),
            "user.sessions.device browser=Quickstart,os=Google Pixel 8"
        )
    }

    func testFallsBackToWhatItKnowsThenToAnUnknownDevice() {
        XCTAssertEqual(getSessionDeviceName(session(participants: [app]), translate: translate), "Quickstart")
        XCTAssertEqual(getSessionDeviceName(session(), translate: translate), "user.sessions.unknown_device")
    }

    // MARK: - getSessionIp

    func testPrefersWhereTheSessionWasLastUsed() {
        XCTAssertEqual(getSessionIp(session(creationIp: "198.51.100.1", lastActiveIp: "203.0.113.7")), "203.0.113.7")
    }

    func testFallsBackToWhereTheSessionSignedInThenToNothing() {
        XCTAssertEqual(getSessionIp(session(creationIp: "198.51.100.1")), "198.51.100.1")
        XCTAssertNil(getSessionIp(session()))
    }

    // MARK: - describeSessionList

    func testListsTheCurrentSessionFirstAndKeepsTheServerOrderForTheRest() {
        let list = [session("a", isCurrent: false), session("b", isCurrent: true), session("c", isCurrent: false)]

        XCTAssertEqual(describeSessionList(list, totalResults: 3, translate: translate).sessions.map(\.id), ["b", "a", "c"])
    }

    func testCountsEverySessionTheServerReportsNotOnlyTheListedPage() {
        let description = describeSessionList([session("a", isCurrent: true)], totalResults: 12, translate: translate)

        XCTAssertEqual(description.summary, "user.sessions.summary count=12")
        XCTAssertEqual(description.totalResults, 12)
    }

    func testSaysALoneCurrentSessionIsTheOnlyOneAndNothingForALoneOtherSession() {
        XCTAssertEqual(
            describeSessionList([session("a", isCurrent: true)], translate: translate).summary,
            "user.sessions.summary.only"
        )
        XCTAssertNil(describeSessionList([session("a", isCurrent: false)], translate: translate).summary)
        XCTAssertNil(describeSessionList([], translate: translate).summary)
    }

    func testOffersRevokingTheOtherSessionsOnlyWhenThereAreSomeAndTheCurrentOneIsKnown() {
        let current = session("a", isCurrent: true)
        let other = session("b", isCurrent: false)

        XCTAssertTrue(describeSessionList([current, other], totalResults: 2, translate: translate).hasOtherSessions)
        XCTAssertFalse(describeSessionList([current], totalResults: 1, translate: translate).hasOtherSessions)
        // The current session is on another page.
        XCTAssertTrue(describeSessionList([other], totalResults: 2, translate: translate).hasOtherSessions)
        // No session is the current one, so revoking "the others" would revoke them all.
        XCTAssertFalse(
            describeSessionList([session("a", isCurrent: false), other], totalResults: 2, translate: translate)
                .hasOtherSessions
        )
    }
}
