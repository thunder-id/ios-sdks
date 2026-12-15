// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

@testable import ThunderID
import XCTest

/// `GET /users/me/meta`: the schema and the self-service flows, and which flow a self attribute verification
/// starts.
final class UsersMeMetaTests: XCTestCase {
    private let schemaJSON = #""schema":{"email":{"type":"email","displayName":"Email"}}"#

    override func setUp() {
        super.setUp()
        StubBackend.reset()
    }

    override func tearDown() {
        StubBackend.reset()
        super.tearDown()
    }

    private func decode(_ json: String) throws -> UsersMeMetaResponse {
        try JSONDecoder().decode(UsersMeMetaResponse.self, from: Data(json.utf8))
    }

    private func makeClient() async throws -> ThunderIDClient {
        let storage = InMemoryStorageAdapter()
        try TokenStore(storage: storage).save(
            TokenResponse(accessToken: "user-token", tokenType: "Bearer", expiresIn: 3600)
        )
        let client = ThunderIDClient()
        let config = ThunderIDConfig(baseUrl: "https://localhost:8090", clientId: "client")
        _ = try await client.initialize(config: config, storage: storage, session: StubBackend.makeSession())
        return client
    }

    // MARK: - Decoding

    func testReadsTheSchemaAndTheFlowTheServerNames() throws {
        let meta = try decode(#"{\#(schemaJSON),"flows":{"attributeVerification":{"handle":"email-link"}}}"#)

        XCTAssertEqual(meta.schema["email"]?.type, "email")
        XCTAssertEqual(meta.schema["email"]?.displayName, "Email")
        XCTAssertEqual(meta.flows, SelfFlows(attributeVerification: SelfFlow(handle: "email-link")))
    }

    func testAServerThatNamesNoFlowLeavesItUnset() throws {
        XCTAssertNil(try decode(#"{\#(schemaJSON),"flows":{}}"#).flows.attributeVerification)
        XCTAssertNil(try decode(#"{\#(schemaJSON)}"#).flows.attributeVerification)
    }

    /// The schema still loads when `flows`, or a key the server adds later, has a shape this SDK does not read.
    func testAnUnexpectedShapeBesideTheSchemaDoesNotStopItLoading() throws {
        let bodies = [
            #"{\#(schemaJSON),"flows":{"attributeVerification":"email-link"}}"#,
            #"{\#(schemaJSON),"flows":{"attributeVerification":{"handle":42}}}"#,
            #"{\#(schemaJSON),"flows":"email-link"}"#,
            #"{\#(schemaJSON),"flows":{},"policies":["a",1],"version":2}"#
        ]
        for body in bodies {
            let meta = try decode(body)
            XCTAssertEqual(meta.schema["email"]?.type, "email", body)
            XCTAssertNil(meta.flows.attributeVerification, body)
        }
    }

    func testGetUserMetaReadsUsersMeMetaWithTheAccessToken() async throws {
        StubBackend.reply("/users/me/meta", #"{\#(schemaJSON),"flows":{"attributeVerification":{"handle":"h"}}}"#)
        let client = try await makeClient()

        let meta = try await client.getUserMeta()
        let schema = try await client.getUserSchema()

        XCTAssertEqual(meta.flows.attributeVerification?.handle, "h")
        XCTAssertEqual(schema["email"]?.type, "email")
        let sent = try XCTUnwrap(StubBackend.requests.first { $0.request.url?.path == "/users/me/meta" })
        XCTAssertEqual(sent.request.httpMethod, "GET")
        XCTAssertEqual(sent.header("Authorization"), "Bearer user-token")
    }

    // MARK: - Which flow starts

    func testTheAppsHandleWinsOverTheServers() {
        let flows = SelfFlows(attributeVerification: SelfFlow(handle: "email-link"))

        XCTAssertEqual(AttributeVerification.resolveFlowHandle("app-flow", selfFlows: flows), "app-flow")
    }

    func testTheServersHandleIsUsedWhenTheAppNamesNone() {
        let flows = SelfFlows(attributeVerification: SelfFlow(handle: "email-link"))

        XCTAssertEqual(AttributeVerification.resolveFlowHandle(nil, selfFlows: flows), "email-link")
        XCTAssertEqual(AttributeVerification.resolveFlowHandle(" \n", selfFlows: flows), "email-link")
    }

    func testTheShippedHandleIsUsedWhenNeitherNamesOne() {
        let shipped = AttributeVerification.defaultFlowHandle

        XCTAssertEqual(AttributeVerification.resolveFlowHandle(nil, selfFlows: nil), shipped)
        XCTAssertEqual(AttributeVerification.resolveFlowHandle(nil, selfFlows: SelfFlows()), shipped)
        XCTAssertEqual(
            AttributeVerification.resolveFlowHandle(nil, selfFlows: SelfFlows(attributeVerification: SelfFlow(handle: " "))),
            shipped
        )
    }
}
