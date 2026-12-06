// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
@testable import ThunderID
import XCTest
@testable import ThunderIDSwiftUI

/// Covers the Credentials panel and the reset-link action of the user details components.
@MainActor
final class UserDetailsCredentialResetTests: XCTestCase {
    private let i18n = ThunderIDI18n(language: "en-US", storageKey: "user_details_credential_reset_tests_locale")

    private final class Captured<Value> {
        var value: Value?
    }

    private func user(status: String? = nil, readOnly: Bool = false) throws -> ManagedUser {
        let statusJSON = status.map { #","status":{"value":"\#($0)"}"# } ?? ""
        let json = #"{"id":"u-1","ouId":"ou","type":"customer","display":"Aiko Tanaka","isReadOnly":\#(readOnly),"#
            + #""attributes":{"given_name":"Aiko"}\#(statusJSON)}"#
        return try JSONDecoder().decode(ManagedUser.self, from: Data(json.utf8))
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

    private func capture(_ details: (@escaping (UserDetailsState) -> Text) -> BaseUserDetails<Text>) throws
        -> UserDetailsState {
        let captured = Captured<UserDetailsState>()
        render(details { state in
            captured.value = state
            return Text(state.displayName)
        })
        return try XCTUnwrap(captured.value)
    }

    // MARK: - Strings

    func testEveryResetStringIsInEveryLocale() {
        let keys = [
            "admin.users.details.credentials",
            "admin.users.details.credentials.reset",
            "admin.users.details.credentials.reset_confirm",
            "admin.users.details.credentials.sent",
            "admin.users.details.credentials.error",
            "admin.users.details.credentials.held",
            "admin.users.details.credentials.load_error"
        ]
        let locales = ["en-US", "fr-FR", "hi-IN", "ja-JP", "pt-BR", "pt-PT", "si-LK", "ta-IN", "te-IN"]
        for locale in locales {
            let bundle = ThunderIDI18n(language: locale, storageKey: "user_details_credential_reset_\(locale)")
            for key in keys {
                XCTAssertNotEqual(bundle.resolve(key), key, "\(locale) has no \(key)")
            }
        }
        XCTAssertEqual(
            i18n.resolve("admin.users.details.credentials.reset_confirm", ["name": "Aiko", "credential": "password"]),
            "Send Aiko a reset link for password? The current value stops working as soon as the link is sent."
        )
    }

    // MARK: - Offering the action

    func testOffersTheActionOnlyWhenEnabledAndTheServerNamesAFlow() {
        let configured: [AdministrationFlowConfigKey: String] = [.adminUserCredentialReset: "admin-reset"]

        XCTAssertEqual(adminCredentialResetFlowHandle(enabled: true, configuredFlows: configured), "admin-reset")
        XCTAssertNil(adminCredentialResetFlowHandle(enabled: false, configuredFlows: configured))
        XCTAssertNil(adminCredentialResetFlowHandle(enabled: true, configuredFlows: nil))
        XCTAssertNil(adminCredentialResetFlowHandle(enabled: true, configuredFlows: [.adminUserCredentialReset: ""]))
        XCTAssertNil(adminCredentialResetFlowHandle(enabled: true, configuredFlows: [.adminAttributeVerification: "v"]))
    }

    func testReadsTheUserTypeWhileTheResetIsOn() throws {
        XCTAssertEqual(
            detailsUserTypeHandle(user: try user(), attributeVerification: false, credentialReset: true),
            "customer"
        )
        XCTAssertNil(detailsUserTypeHandle(user: try user(), attributeVerification: false, credentialReset: false))
    }

    // MARK: - Built-in view

    func testRendersThePanelTheHeldReasonAndTheSentMessage() throws {
        render(BaseUserDetails(user: try user(), resettableCredentials: ["password"], onSendCredentialReset: { _ in }))
        render(
            BaseUserDetails(
                user: try user(status: "SUSPENDED"),
                resettableCredentials: ["password"],
                onSendCredentialReset: { _ in }
            )
        )
        render(
            BaseUserDetails(
                user: try user(),
                resettableCredentials: ["password"],
                isSendingCredentialReset: true,
                sentCredentialReset: "password",
                onSendCredentialReset: { _ in }
            )
        )
    }

    // MARK: - Custom render

    func testHandsCustomContentTheResetStateAndAction() throws {
        var sent: [String] = []

        let state = try capture { content in
            BaseUserDetails(
                user: try? self.user(status: "LOCKED"),
                resettableCredentials: ["password"],
                sentCredentialReset: "password",
                onSendCredentialReset: { sent.append($0) },
                content: content
            )
        }

        XCTAssertEqual(state.resettableCredentials, ["password"])
        XCTAssertFalse(state.credentialResetHeld)
        XCTAssertEqual(state.sentCredentialReset, "password")
        state.onSendCredentialReset?("given_name")
        state.onSendCredentialReset?("password")
        XCTAssertEqual(sent, ["password"])
    }

    func testOffersNothingUnlessTheAppTurnsItOn() throws {
        let state = try capture { content in
            BaseUserDetails(user: try? self.user(), resettableCredentials: ["password"], content: content)
        }

        XCTAssertEqual(state.resettableCredentials, [])
        XCTAssertNil(state.onSendCredentialReset)
    }

    func testOffersNothingForAReadOnlyUser() throws {
        let state = try capture { content in
            BaseUserDetails(
                user: try? self.user(readOnly: true),
                resettableCredentials: ["password"],
                onSendCredentialReset: { _ in },
                content: content
            )
        }

        XCTAssertEqual(state.resettableCredentials, [])
        XCTAssertNil(state.onSendCredentialReset)
    }

    func testHoldsTheActionForASuspendedOrExpiredUser() throws {
        for status in ["SUSPENDED", "EXPIRED"] {
            let state = try capture { content in
                BaseUserDetails(
                    user: try? self.user(status: status),
                    resettableCredentials: ["password"],
                    onSendCredentialReset: { _ in XCTFail("A held account must not be sent a link") },
                    content: content
                )
            }
            XCTAssertEqual(state.resettableCredentials, ["password"])
            XCTAssertTrue(state.credentialResetHeld)
            XCTAssertNil(state.onSendCredentialReset)
        }
    }

    func testSuppressesSendingWhileAnotherOperationRuns() throws {
        let operations: [(saving: Bool, verifying: Bool, resetting: Bool, lifecycle: Bool, deleting: Bool)] = [
            (true, false, false, false, false),
            (false, true, false, false, false),
            (false, false, true, false, false),
            (false, false, false, true, false),
            (false, false, false, false, true)
        ]
        for running in operations {
            let state = try capture { content in
                BaseUserDetails(
                    user: try? self.user(),
                    isDeleting: running.deleting,
                    isUpdating: running.saving,
                    isRunningLifecycleAction: running.lifecycle,
                    isSendingVerification: running.verifying,
                    resettableCredentials: ["password"],
                    isSendingCredentialReset: running.resetting,
                    onSendCredentialReset: { _ in XCTFail("A pending operation must prevent sending") },
                    content: content
                )
            }
            XCTAssertNil(state.onSendCredentialReset)
        }
    }
}
