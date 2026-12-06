// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Which credentials an administrator can send a reset link for, and when.
public enum AdminCredentialReset {
    /// Names of the credentials in a user type's schema that a reset link can be sent for, sorted. Only a
    /// text credential qualifies: the reset flow refuses a number credential.
    public static func resettableCredentials(in schema: EntityTypeSchema?) -> [String] {
        (schema ?? [:])
            .filter { $0.value.type.lowercased() == "string" && $0.value.credential == true }
            .map(\.key)
            .sorted()
    }

    /// Whether an account in this status cannot be sent a reset link. The server refuses the reset for a
    /// suspended or expired account; a locked account stays eligible, since a new credential is how it
    /// recovers.
    public static func isHeld(_ status: AccessStatusValue?) -> Bool {
        status == .suspended || status == .expired
    }
}

public extension UsersAPI {
    // MARK: - Credential reset

    /// Sends a user a link to set a new value for one of their credentials, through the server's
    /// administrator-initiated reset flow. Once the link is sent, the flow removes the current value, so
    /// the credential stops working until the user sets a new one from the link. The flow then pauses; the
    /// user finishes it without the administrator. The request goes to `{baseUrl}/flow/execute` with the
    /// administrator's token.
    ///
    /// Returns only when the flow reports the email as sent.
    ///
    /// - Parameters:
    ///   - id: The user's identifier.
    ///   - credential: The credential attribute to reset, such as `password`. Only a text credential can be
    ///     reset this way.
    ///   - handle: Handle of the administrator-initiated reset flow to run. When `nil`, the handle the server
    ///     names under `adminUserCredentialResetFlow` in the `flow` server-config section. The flow must send
    ///     the link by email.
    /// - Throws: ``ThunderIDErrorCode/invalidInput`` before any request when `id` or `credential` is blank;
    ///   ``ThunderIDErrorCode/administrationFlowNotConfigured`` when no handle is given and the server
    ///   names none;
    ///   ``ThunderIDErrorCode/administrationFlowFailed`` when a step refuses, with the step's error (such
    ///   as `FET-1114` for a suspended user) as ``ThunderIDError/flowError``, or when the flow does not
    ///   report the email as sent, in which case the credential may already be removed and the link should
    ///   be sent again; the usual API errors when the server refuses the request.
    func sendCredentialReset(
        id: String,
        credential: String,
        handle: String? = nil,
        fetcher: ThunderIDFetcher? = nil
    ) async throws {
        guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !credential.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ThunderIDError(code: .invalidInput, message: "A user identifier and a credential are required.")
        }
        try transport.requireFlowBaseUrl()
        let flowHandle: String
        if let handle, !handle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            flowHandle = handle
        } else if let configured = try await transport.administrationFlows.resolveHandles(
            [.adminUserCredentialReset],
            fetcher: fetcher
        )[.adminUserCredentialReset] {
            flowHandle = configured
        } else {
            throw ThunderIDError(
                code: .administrationFlowNotConfigured,
                message: "No credential reset flow is configured, so no link was sent. Set the "
                    + "\(AdministrationFlowConfigKey.adminUserCredentialReset.rawValue) handle in the server "
                    + "configuration."
            )
        }
        let request = AdminInitiatedFlowRequest(
            handle: flowHandle,
            inputs: [AdministrationFlowInput.credential: credential, AdministrationFlowInput.subject: id]
        )
        var sensitiveTransport = transport
        sensitiveTransport.isSensitive = true
        let result: AdministrationFlowExecutionResponse = try await sensitiveTransport.server(
            method: "POST",
            path: "flow/execute",
            body: try JSONEncoder().encode(request),
            fetcher: fetcher,
            observe: false
        )
        try Self.checkSentCredentialReset(result)
    }
}

extension UsersAPI {
    /// Accepts only `INCOMPLETE` with `emailSent` set to `"true"`; anything else is a refusal.
    static func checkSentCredentialReset(_ result: AdministrationFlowExecutionResponse) throws {
        if result.flowStatus == "INCOMPLETE", result.data?.additionalData?[AdministrationFlowData.emailSent] == "true" {
            return
        }
        if result.flowStatus == "ERROR" {
            let flowError = result.error ?? FlowError()
            throw ThunderIDError(
                code: .administrationFlowFailed,
                message: flowError.message?.defaultValue ?? flowError.description?.defaultValue
                    ?? "The reset link was not sent.",
                flowError: flowError
            )
        }
        throw ThunderIDError(
            code: .administrationFlowFailed,
            message: "The credential reset flow did not report a sent link. The credential may already be "
                + "removed, so send the link again."
        )
    }
}
