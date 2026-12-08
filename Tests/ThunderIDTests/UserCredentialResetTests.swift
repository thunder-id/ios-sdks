// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

@testable import ThunderID
import XCTest

/// Covers sending a user a credential reset link through the administrator-initiated flow, and which
/// credentials and accounts an admin view offers it for.
final class UserCredentialResetTests: XCTestCase {
    private let sent = #"{"executionId":"e-1","flowStatus":"INCOMPLETE","type":"VIEW","data":{"additionalData":"#
        + #"{"emailSent":"true"}}}"#

    private static let configured = #"{"adminUserCredentialResetFlow":{"defaultHandle":"admin-reset"}}"#

    // MARK: - Sending a link

    func testStartsTheAdminInitiatedFlowWithTheAdministratorsToken() async throws {
        let server = ManagementTestServer()
        server.execution = sent
        server.config = Self.configured
        let client = try await server.makeClient()

        try await client.users.sendCredentialReset(id: "u-1", credential: "password", fetcher: server.fetcher)

        XCTAssertEqual(
            server.calls,
            ["GET https://localhost:8090/server-config/flow", "POST https://localhost:8090/flow/execute"]
        )
        XCTAssertEqual(server.requests.last?.value(forHTTPHeaderField: "Authorization"), "Bearer admin-token")
        let body = try XCTUnwrap(server.executions.first)
        XCTAssertEqual(body["flowType"] as? String, "ADMIN_INITIATED")
        XCTAssertEqual(body["handle"] as? String, "admin-reset")
        XCTAssertEqual(body["inputs"] as? [String: String], ["subject": "u-1", "credential": "password"])
        XCTAssertEqual(body["verbose"] as? Bool, true)
        XCTAssertNil(body["flowId"])
        XCTAssertNil(body["applicationId"])
    }

    func testRefusesWhenTheServerNamesNoFlowAndNoHandleIsGiven() async throws {
        let server = ManagementTestServer()
        server.execution = sent
        server.config = #"{"adminAttributeVerificationFlow":{"defaultHandle":"verify"}}"#
        let client = try await server.makeClient()

        let error = await assertThrowsThunderIDError(.administrationFlowNotConfigured) {
            try await client.users.sendCredentialReset(id: "u-1", credential: "password", fetcher: server.fetcher)
        }

        XCTAssertTrue(error?.message.contains("adminUserCredentialResetFlow") == true)
        XCTAssertEqual(server.calls, ["GET https://localhost:8090/server-config/flow"])
    }

    func testRunsTheFlowTheAppNames() async throws {
        let server = ManagementTestServer()
        server.execution = sent
        let client = try await server.makeClient()

        try await client.users.sendCredentialReset(
            id: "u-1",
            credential: "password",
            handle: "custom-reset",
            fetcher: server.fetcher
        )

        XCTAssertEqual(server.executions.first?["handle"] as? String, "custom-reset")
        XCTAssertEqual(server.calls, ["POST https://localhost:8090/flow/execute"], "The server config is not read")
    }

    func testRaisesTheRefusingStepsCode() async throws {
        let server = ManagementTestServer()
        server.config = Self.configured
        server.execution = #"{"flowStatus":"ERROR","error":{"code":"FET-1114","# +
            #""message":{"key":"k","defaultValue":"The user is suspended"}}}"#
        let client = try await server.makeClient()

        let error = await assertThrowsThunderIDError(.administrationFlowFailed) {
            try await client.users.sendCredentialReset(id: "u-1", credential: "password", fetcher: server.fetcher)
        }

        XCTAssertEqual(error?.flowError?.code, "FET-1114")
        XCTAssertEqual(error?.message, "The user is suspended")
        XCTAssertTrue(error?.isAdministrationFlowError == true)
    }

    func testRefusesAFlowThatDoesNotReportTheEmailAsSent() async throws {
        let server = ManagementTestServer()
        server.config = Self.configured
        let client = try await server.makeClient()

        for execution in [
            #"{"flowStatus":"INCOMPLETE","data":{"additionalData":{"emailSent":"false"}}}"#,
            #"{"flowStatus":"INCOMPLETE","data":{"additionalData":{}}}"#,
            #"{"flowStatus":"COMPLETE","data":{"additionalData":{"emailSent":"true"}}}"#
        ] {
            server.execution = execution
            let error = await assertThrowsThunderIDError(.administrationFlowFailed) {
                try await client.users.sendCredentialReset(id: "u-1", credential: "password", fetcher: server.fetcher)
            }
            XCTAssertNil(error?.flowError)
            XCTAssertTrue(error?.message.contains("did not report a sent link") == true)
        }
    }

    func testKeepsAnHTTPRefusalAsTheAPIError() async throws {
        let server = ManagementTestServer()
        server.config = Self.configured
        server.execution = #"{"code":"FES-1017","message":"Forbidden"}"#
        server.executionStatus = 403
        let client = try await server.makeClient()

        await assertThrowsThunderIDError(.forbidden) {
            try await client.users.sendCredentialReset(id: "u-1", credential: "password", fetcher: server.fetcher)
        }
    }

    func testRefusesABlankUserOrCredentialBeforeAnyRequest() async throws {
        let server = ManagementTestServer()
        let client = try await server.makeClient()

        for (id, credential) in [("", "password"), ("  ", "password"), ("u-1", ""), ("u-1", " \n")] {
            await assertThrowsThunderIDError(.invalidInput) {
                try await client.users.sendCredentialReset(id: id, credential: credential, fetcher: server.fetcher)
            }
        }
        XCTAssertTrue(server.requests.isEmpty)
    }

    // MARK: - Eligibility

    func testOffersOnlyTextCredentials() {
        let schema: EntityTypeSchema = [
            "password": .init(type: "string", credential: true),
            "pin": .init(type: "number", credential: true),
            "apiKey": .init(type: "string", credential: true),
            "email": .init(type: "string")
        ]

        XCTAssertEqual(AdminCredentialReset.resettableCredentials(in: schema), ["apiKey", "password"])
        XCTAssertEqual(AdminCredentialReset.resettableCredentials(in: nil), [])
    }

    func testHoldsTheResetForSuspendedAndExpiredAccountsOnly() {
        XCTAssertTrue(AdminCredentialReset.isHeld(.suspended))
        XCTAssertTrue(AdminCredentialReset.isHeld(.expired))
        XCTAssertFalse(AdminCredentialReset.isHeld(.locked), "A new credential is how a locked account recovers")
        XCTAssertFalse(AdminCredentialReset.isHeld(.active))
        XCTAssertFalse(AdminCredentialReset.isHeld(nil))
    }
}
