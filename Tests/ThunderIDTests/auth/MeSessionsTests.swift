// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

@testable import ThunderID
import XCTest

/// Covers the signed-in user's own sessions (`/users/me/sessions`): the requests and the models they decode.
final class MeSessionsTests: OAuthTestCase {
    private let session = #"""
    {"id":"sess-1","subjectId":"user-1","type":"SSO","isCurrent":true,
     "authenticatedAt":"2026-10-14T09:00:00Z","createdAt":"2026-10-14T09:00:00Z",
     "lastActiveAt":"2026-10-14T09:05:00Z","lastActiveIp":"203.0.113.7",
     "userAgent":"ThunderID-iOS/1.4.0 (iOS 18.0; iPhone 15)",
     "participants":[{"appId":"app-1","appName":"Quickstart","type":"app",
       "firstJoinedAt":"2026-10-14T09:00:00Z","lastActiveAt":"2026-10-14T09:05:00Z"}]}
    """#

    private func signIn() async throws {
        try await makeClient()
        try storeSession(["sub": "user-1"])
    }

    private var sessionRequests: [StubBackend.Recorded] {
        StubBackend.requests.filter { $0.path.hasPrefix("/users/me/sessions") }
    }

    // MARK: - Requests

    func testListsTheUsersSessionsWithTheirOwnToken() async throws {
        try await signIn()
        StubBackend.reply(
            "/users/me/sessions",
            #"{"totalResults":3,"startIndex":11,"count":1,"sessions":[\#(session)]}"#
        )

        let page = try await client.getMeSessions(limit: 5, offset: 10)

        let request = try XCTUnwrap(StubBackend.requests(to: "/users/me/sessions").first)
        XCTAssertEqual(request.request.httpMethod, "GET")
        XCTAssertEqual(request.request.url?.query, "limit=5&offset=10")
        XCTAssertEqual(request.header("Authorization"), "Bearer \(store.accessToken()!)")
        XCTAssertEqual(page.totalResults, 3)
        let first = try XCTUnwrap(page.sessions.first)
        XCTAssertEqual(first.isCurrent, true)
        XCTAssertEqual(first.type, .sso)
        XCTAssertEqual(first.participants.first?.type, .app)
        XCTAssertEqual(first.participants.first?.appName, "Quickstart")
    }

    func testListsWithoutOptionsSendsNoQuery() async throws {
        try await signIn()
        StubBackend.reply("/users/me/sessions", #"{"totalResults":0,"startIndex":1,"count":0,"sessions":[]}"#)

        _ = try await client.getMeSessions()

        XCTAssertNil(StubBackend.requests(to: "/users/me/sessions").first?.request.url?.query)
    }

    func testRevokesOneSessionAndEncodesItsId() async throws {
        try await signIn()
        let outcome = #""type":"app","credentials":"revoked","notification":"requested","channel":"backchannel_logout","#
        let revoked = #"{"sessions":["# + session.replacingOccurrences(of: #""type":"app","#, with: outcome) + "]}"
        StubBackend.reply("/users/me/sessions/sess/1", revoked)

        let result = try await client.revokeMeSession(sessionId: "sess/1")

        let request = try XCTUnwrap(sessionRequests.first)
        XCTAssertEqual(request.request.httpMethod, "DELETE")
        XCTAssertTrue(request.request.url?.absoluteString.hasSuffix("/users/me/sessions/sess%2F1") == true)
        let participant = try XCTUnwrap(result.sessions.first?.participants.first)
        XCTAssertEqual(participant.credentials, .revoked)
        XCTAssertEqual(participant.notification, .requested)
        XCTAssertEqual(participant.channel, "backchannel_logout")
    }

    func testRevokesTheOtherSessionsKeepingTheCurrentOne() async throws {
        try await signIn()
        StubBackend.reply("/users/me/sessions", #"{"sessions":[\#(session)]}"#)

        let result = try await client.revokeMeSessions(excludeCurrent: true)

        let request = try XCTUnwrap(StubBackend.requests(to: "/users/me/sessions").first)
        XCTAssertEqual(request.request.httpMethod, "DELETE")
        XCTAssertEqual(request.request.url?.query, "excludeCurrent=true")
        XCTAssertEqual(result.sessions.map(\.id), ["sess-1"])
    }

    func testRevokesEverySessionWithoutAQuery() async throws {
        try await signIn()
        StubBackend.reply("/users/me/sessions", status: 204, "")

        _ = try await client.revokeMeSessions()

        let request = try XCTUnwrap(StubBackend.requests(to: "/users/me/sessions").first)
        XCTAssertEqual(request.request.httpMethod, "DELETE")
        XCTAssertNil(request.request.url?.query)
    }

    func testReturnsNoSessionsWhenTheServerRevokedNone() async throws {
        try await signIn()
        StubBackend.reply("/users/me/sessions/sess-1", status: 204, "")
        StubBackend.reply("/users/me/sessions", status: 200, "")

        let one = try await client.revokeMeSession(sessionId: "sess-1")
        let others = try await client.revokeMeSessions(excludeCurrent: true)

        XCTAssertEqual(one, ManagedSessionRevocationResponse(sessions: []))
        XCTAssertEqual(others, ManagedSessionRevocationResponse(sessions: []))
    }

    func testReportsADelegatedTokenAsForbidden() async throws {
        try await signIn()
        StubBackend.reply("/users/me/sessions/sess-1", status: 403, #"{"code":"SSM-1007"}"#)

        await assertThrows(.forbidden) { _ = try await self.client.revokeMeSession(sessionId: "sess-1") }
    }

    func testRejectsKeepingTheCurrentSessionWhenTheTokenIdentifiesNone() async throws {
        try await signIn()
        StubBackend.reply(
            "/users/me/sessions",
            status: 400,
            #"{"code":"SSM-1006","message":{"key":"error.sessionmgt.current_session_unknown","# +
                #""defaultValue":"Current session unknown"}}"#
        )

        do {
            _ = try await client.revokeMeSessions(excludeCurrent: true)
            XCTFail("Expected invalidInput")
        } catch let error as ThunderIDError {
            XCTAssertEqual(error.code, .invalidInput)
            XCTAssertEqual(error.serverError?.code, "SSM-1006")
        }
    }

    func testRefusesABlankSessionIdWithoutCallingTheServer() async throws {
        try await signIn()

        await assertThrows(.invalidInput) { _ = try await self.client.revokeMeSession(sessionId: " ") }

        XCTAssertTrue(sessionRequests.isEmpty)
    }

    func testFailsBeforeInitialization() async {
        await assertThrows(.sdkNotInitialized) { _ = try await ThunderIDClient().getMeSessions() }
        await assertThrows(.sdkNotInitialized) { _ = try await ThunderIDClient().revokeMeSessions() }
    }

    // MARK: - Models

    func testDecodesASessionWithoutOptionalFieldsAndKeepsUnknownValues() throws {
        let json = #"{"id":"s","subjectId":"u","type":"FUTURE","subjectType":"robot","authenticatedAt":"a","#
            + #""createdAt":"c","lastActiveAt":"l"}"#
        let decoded = try JSONDecoder().decode(ManagedSession.self, from: Data(json.utf8))

        XCTAssertEqual(decoded.type.rawValue, "FUTURE")
        XCTAssertEqual(decoded.subjectType?.rawValue, "robot")
        XCTAssertTrue(decoded.participants.isEmpty)
        XCTAssertNil(decoded.isCurrent)
        XCTAssertNil(decoded.userAgent)
    }
}
