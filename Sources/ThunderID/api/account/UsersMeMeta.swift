// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// A `SELF` flow the server names for a self-service task.
public struct SelfFlow: Codable, Equatable {
    /// Handle to start the flow with.
    public let handle: String

    public init(handle: String) {
        self.handle = handle
    }
}

/// The `SELF` flows the server names for self-service tasks, from `GET /users/me/meta`. A task the server
/// names no flow for is `nil`.
public struct SelfFlows: Codable, Equatable {
    /// The flow that verifies one of the user's attributes, such as their email address.
    public let attributeVerification: SelfFlow?

    public init(attributeVerification: SelfFlow? = nil) {
        self.attributeVerification = attributeVerification
    }

    private enum CodingKeys: String, CodingKey {
        case attributeVerification
    }

    /// An entry of another shape reads as not named, so the shipped flow starts unless the app names one.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        attributeVerification = try? container.decodeIfPresent(SelfFlow.self, forKey: .attributeVerification)
    }
}

/// Response of `GET /users/me/meta`: the user type schema and the self-service flows.
public struct UsersMeMetaResponse: Decodable {
    /// The attribute schema of the user's type, keyed by attribute name.
    public let schema: [String: AttributeSchema]
    /// The self-service flows the server names; empty when it names none.
    public let flows: SelfFlows

    public init(schema: [String: AttributeSchema] = [:], flows: SelfFlows = SelfFlows()) {
        self.schema = schema
        self.flows = flows
    }

    private enum CodingKeys: String, CodingKey {
        case schema
        case flows
    }

    /// Reads only `schema` and `flows`, so a key the server adds later never stops the schema from loading,
    /// and `flows` of another shape reads as naming no flow.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schema = try container.decodeIfPresent([String: AttributeSchema].self, forKey: .schema) ?? [:]
        flows = (try? container.decodeIfPresent(SelfFlows.self, forKey: .flows)) ?? SelfFlows()
    }
}
