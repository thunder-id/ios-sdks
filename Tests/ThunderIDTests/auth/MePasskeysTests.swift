// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

@testable import ThunderID
import XCTest

/// Covers the signed-in user's own passkeys (`/users/me/passkeys`): the requests, the models they decode and
/// the error keys a failure resolves to.
final class MePasskeysTests: OAuthTestCase {
    private let credential = PasskeyRegistrationCredential(
        id: "cred-1",
        response: .init(attestationObject: "att", clientDataJSON: "cdj")
    )

    private func signIn() async throws {
        try await makeClient()
        try storeSession(["sub": "user-1"])
    }

    private var passkeyRequests: [StubBackend.Recorded] {
        StubBackend.requests.filter { $0.path.hasPrefix("/users/me/passkeys") }
    }

    // MARK: - Requests

    func testListsThePasskeysWithTheUsersOwnToken() async throws {
        try await signIn()
        StubBackend.reply("/users/me/passkeys", #"{"passkeys":[{"id":"cred-1","name":"Work laptop"},{"id":"cred-2"}]}"#)

        let result = try await client.getMePasskeys()

        let request = try XCTUnwrap(StubBackend.requests(to: "/users/me/passkeys").first)
        XCTAssertEqual(request.request.httpMethod, "GET")
        XCTAssertEqual(request.header("Authorization"), "Bearer \(store.accessToken()!)")
        XCTAssertEqual(result.passkeys, [Passkey(id: "cred-1", name: "Work laptop"), Passkey(id: "cred-2")])
    }

    func testReadsAMissingListAsEmpty() async throws {
        try await signIn()
        StubBackend.reply("/users/me/passkeys", "{}")

        let result = try await client.getMePasskeys()

        XCTAssertTrue(result.passkeys.isEmpty)
    }

    func testStartsAddingAPasskeyWithTheRelyingPartyId() async throws {
        try await signIn()
        StubBackend.reply(
            "/users/me/passkeys/register/start",
            #"{"publicKeyCredentialCreationOptions":{"challenge":"abc","rp":{"id":"example.com"},"#
                + #""user":{"id":"dXNlcg","name":"liam"}},"sessionToken":"st"}"#
        )

        let result = try await client.startMePasskeyRegistration(relyingPartyId: "example.com")

        let request = try XCTUnwrap(StubBackend.requests(to: "/users/me/passkeys/register/start").first)
        XCTAssertEqual(request.request.httpMethod, "POST")
        XCTAssertEqual(request.json as NSDictionary?, ["relyingPartyId": "example.com"])
        XCTAssertEqual(result.sessionToken, "st")
        let options = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(try result.creationOptionsJson().utf8)) as? [String: Any]
        )
        XCTAssertEqual(options["challenge"] as? String, "abc")
        XCTAssertEqual((options["rp"] as? [String: Any])?["id"] as? String, "example.com")
    }

    func testLeavesTheRelyingPartyIdToTheServerWhenNoneIsGiven() async throws {
        try await signIn()
        StubBackend.reply(
            "/users/me/passkeys/register/start",
            #"{"publicKeyCredentialCreationOptions":{},"sessionToken":"st"}"#
        )

        _ = try await client.startMePasskeyRegistration()

        let request = try XCTUnwrap(StubBackend.requests(to: "/users/me/passkeys/register/start").first)
        XCTAssertEqual(request.json as NSDictionary?, [:])
    }

    func testFinishesAddingAPasskeyWithTheCredentialSessionTokenAndTrimmedName() async throws {
        try await signIn()
        StubBackend.reply("/users/me/passkeys/register/finish", status: 201, #"{"id":"cred-1","name":"Work laptop"}"#)

        let passkey = try await client.finishMePasskeyRegistration(
            credential: credential,
            sessionToken: "st",
            name: "  Work laptop "
        )

        let request = try XCTUnwrap(StubBackend.requests(to: "/users/me/passkeys/register/finish").first)
        XCTAssertEqual(request.request.httpMethod, "POST")
        let body = try XCTUnwrap(request.json)
        XCTAssertEqual(body["name"] as? String, "Work laptop")
        XCTAssertEqual(body["sessionToken"] as? String, "st")
        let sent = try XCTUnwrap(body["publicKeyCredential"] as? [String: Any])
        XCTAssertEqual(sent["id"] as? String, "cred-1")
        XCTAssertEqual(sent["rawId"] as? String, "cred-1")
        XCTAssertEqual(sent["type"] as? String, "public-key")
        XCTAssertEqual(
            sent["response"] as? NSDictionary,
            ["attestationObject": "att", "clientDataJSON": "cdj"]
        )
        XCTAssertEqual(passkey, Passkey(id: "cred-1", name: "Work laptop"))
    }

    func testOmitsABlankNameWhenFinishing() async throws {
        try await signIn()
        StubBackend.reply("/users/me/passkeys/register/finish", status: 201, #"{"id":"cred-1"}"#)

        _ = try await client.finishMePasskeyRegistration(credential: credential, sessionToken: "st", name: "  ")

        let body = try XCTUnwrap(StubBackend.requests(to: "/users/me/passkeys/register/finish").first?.json)
        XCTAssertNil(body["name"])
    }

    func testRemovesAPasskeyByItsEncodedId() async throws {
        try await signIn()
        StubBackend.reply("/users/me/passkeys/a/b", status: 204, "")

        try await client.deleteMePasskey(passkeyId: "a/b")

        let request = try XCTUnwrap(passkeyRequests.first)
        XCTAssertEqual(request.request.httpMethod, "DELETE")
        XCTAssertTrue(request.request.url?.absoluteString.hasSuffix("/users/me/passkeys/a%2Fb") == true)
    }

    func testCarriesTheServerErrorCode() async throws {
        try await signIn()
        StubBackend.reply(
            "/users/me/passkeys/gone",
            status: 404,
            #"{"code":"PSK-1010","message":{"key":"k","defaultValue":"Passkey not found"}}"#
        )

        do {
            try await client.deleteMePasskey(passkeyId: "gone")
            XCTFail("Expected notFound")
        } catch let error as ThunderIDError {
            XCTAssertEqual(error.code, .notFound)
            XCTAssertEqual(error.serverError?.code, "PSK-1010")
        }
    }

    func testRefusesABlankPasskeyIdWithoutCallingTheServer() async throws {
        try await signIn()

        await assertThrows(.invalidInput) { try await self.client.deleteMePasskey(passkeyId: " ") }

        XCTAssertTrue(passkeyRequests.isEmpty)
    }

    func testFailsBeforeInitialization() async {
        await assertThrows(.sdkNotInitialized) { _ = try await ThunderIDClient().getMePasskeys() }
        await assertThrows(.sdkNotInitialized) { _ = try await ThunderIDClient().startMePasskeyRegistration() }
    }

    // MARK: - Models

    func testReadsCreationOptionsSentAsAJSONString() throws {
        let json = #"{"publicKeyCredentialCreationOptions":"{\"challenge\":\"abc\",\"timeout\":60000}","#
            + #""sessionToken":"st"}"#
        let decoded = try JSONDecoder().decode(PasskeyRegistrationStartResponse.self, from: Data(json.utf8))

        XCTAssertEqual(decoded.publicKeyCredentialCreationOptions["challenge"]?.value as? String, "abc")
        XCTAssertEqual(decoded.publicKeyCredentialCreationOptions["timeout"]?.value as? Int, 60000)
    }

    func testReadsTheCredentialTheDeviceCreated() {
        let inputs = ["credentialId": "cred-1", "clientDataJSON": "cdj", "attestationObject": "att"]

        XCTAssertEqual(PasskeyRegistrationCredential(attestationInputs: inputs), credential)
        XCTAssertNil(PasskeyRegistrationCredential(attestationInputs: ["credentialId": "cred-1"]))
    }

    // MARK: - Error keys

    func testResolvesServerCodesToTheirOwnMessages() {
        let cases = [
            ("PSK-1010", 404, "user.passkeys.error.not_found"),
            ("PSK-1016", 400, "user.passkeys.error.name_too_long"),
            ("SPK-1002", 403, "user.passkeys.error.delegated"),
            ("SPK-1003", 400, "user.passkeys.error.relying_party")
        ]
        for (code, status, key) in cases {
            let error = ThunderIDError(
                code: status == 403 ? .forbidden : status == 404 ? .notFound : .invalidInput,
                message: "",
                serverError: ServerError.parse(Data(#"{"code":"\#(code)"}"#.utf8))
            )
            XCTAssertEqual(resolvePasskeyErrorKey(error, fallbackKey: "fallback"), key, code)
        }
    }

    func testResolvesTheDevicesFailures() {
        XCTAssertEqual(
            resolvePasskeyErrorKey(ThunderIDError(code: .passkeyCancelled, message: ""), fallbackKey: "fallback"),
            "user.passkeys.error.cancelled"
        )
        XCTAssertEqual(
            resolvePasskeyErrorKey(
                ThunderIDError(code: .passkeyAlreadyRegistered, message: ""),
                fallbackKey: "fallback"
            ),
            "user.passkeys.error.already_registered"
        )
        XCTAssertEqual(
            resolvePasskeyErrorKey(ThunderIDError(code: .passkeyNotSupported, message: ""), fallbackKey: "fallback"),
            "user.passkeys.error.unsupported"
        )
        XCTAssertEqual(
            resolvePasskeyErrorKey(ThunderIDError(code: .passkeyFailed, message: ""), fallbackKey: "fallback"),
            "fallback"
        )
    }

    func testResolvesARefusalWithoutAPasskeyCodeByItsStatus() {
        XCTAssertEqual(
            resolvePasskeyErrorKey(ThunderIDError(code: .forbidden, message: ""), fallbackKey: "fallback"),
            "user.passkeys.error.forbidden"
        )
        XCTAssertEqual(
            resolvePasskeyErrorKey(ThunderIDError(code: .notFound, message: ""), fallbackKey: "fallback"),
            "user.passkeys.error.not_found"
        )
        XCTAssertEqual(
            resolvePasskeyErrorKey(ThunderIDError(code: .serverError, message: ""), fallbackKey: "fallback"),
            "fallback"
        )
        XCTAssertEqual(resolvePasskeyErrorKey(URLError(.timedOut), fallbackKey: "fallback"), "fallback")
    }
}
