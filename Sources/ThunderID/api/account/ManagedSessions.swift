// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Whether a session participant is an application or an agent. A type this SDK does not know keeps its raw
/// value.
public struct ManagedSessionParticipantType: RawRepresentable, Codable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let app = ManagedSessionParticipantType(rawValue: "app")
    public static let agent = ManagedSessionParticipantType(rawValue: "agent")
}

/// What revoking a session did to an application's grant in it. A value this SDK does not know keeps its raw
/// value.
public struct ManagedSessionCredentials: RawRepresentable, Codable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The application's grant in the session was revoked.
    public static let revoked = ManagedSessionCredentials(rawValue: "revoked")
    /// The application's tokens stay valid, because it held none or token revocation is off.
    public static let noneHeld = ManagedSessionCredentials(rawValue: "none_held")
}

/// Whether an application was asked to sign out when its session was revoked. A value this SDK does not know
/// keeps its raw value.
public struct ManagedSessionNotification: RawRepresentable, Codable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// A sign-out request was queued for the application, which does not say it was delivered.
    public static let requested = ManagedSessionNotification(rawValue: "requested")
    /// The application takes no sign-out request.
    public static let notSupported = ManagedSessionNotification(rawValue: "not_supported")
    /// The sign-out request could not be queued.
    public static let failed = ManagedSessionNotification(rawValue: "failed")
}

/// Whom a session belongs to. A value this SDK does not know keeps its raw value.
public struct ManagedSessionSubjectType: RawRepresentable, Codable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let user = ManagedSessionSubjectType(rawValue: "user")
    public static let agent = ManagedSessionSubjectType(rawValue: "agent")
}

/// Whether later sign-ins can reuse a session. A value this SDK does not know keeps its raw value.
public struct ManagedSessionType: RawRepresentable, Codable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Later sign-ins can reuse the session.
    public static let sso = ManagedSessionType(rawValue: "SSO")
    /// The session was recorded for one sign-in alone.
    public static let direct = ManagedSessionType(rawValue: "DIRECT")
}

/// An application, or an agent with its own OAuth client, that has used a session.
public struct ManagedSessionParticipant: Codable, Equatable {
    /// The application's ID, or the agent's.
    public let appId: String
    /// The application's logo URL. `nil` when it sets none or cannot be found. It comes from the server, so
    /// check its scheme before loading it.
    public let appLogoUrl: String?
    /// The application's name, or the agent's display value. `nil` when neither can be found.
    public let appName: String?
    /// Only in a revocation response, when ``notification`` is `requested` or `failed`: how the application is
    /// asked to sign out, such as `backchannel_logout`.
    public let channel: String?
    /// Only in a revocation response: what revoking the session did to the application's grant.
    public let credentials: ManagedSessionCredentials?
    public let firstJoinedAt: String
    public let lastActiveAt: String
    /// Only in a revocation response: whether the application was asked to sign out.
    public let notification: ManagedSessionNotification?
    /// The organization unit the application signed in under. `nil` when the sign-in had none.
    public let ouId: String?
    /// Whether the participant is an application or an agent. `nil` when neither can be found.
    public let type: ManagedSessionParticipantType?

    public init(
        appId: String,
        appLogoUrl: String? = nil,
        appName: String? = nil,
        channel: String? = nil,
        credentials: ManagedSessionCredentials? = nil,
        firstJoinedAt: String,
        lastActiveAt: String,
        notification: ManagedSessionNotification? = nil,
        ouId: String? = nil,
        type: ManagedSessionParticipantType? = nil
    ) {
        self.appId = appId
        self.appLogoUrl = appLogoUrl
        self.appName = appName
        self.channel = channel
        self.credentials = credentials
        self.firstJoinedAt = firstJoinedAt
        self.lastActiveAt = lastActiveAt
        self.notification = notification
        self.ouId = ouId
        self.type = type
    }
}

/// A live session recorded by the ThunderID server. This is a server record, not the tokens the SDK stores
/// for the signed-in user.
public struct ManagedSession: Codable, Equatable, Identifiable {
    public let absoluteExpiresAt: String?
    public let authenticatedAt: String
    public let createdAt: String
    public let creationIp: String?
    public let id: String
    public let idleExpiresAt: String?
    /// Only on the signed-in user's own sessions: whether this session issued the access token the request was
    /// made with. Every session can be false, such as when the token came from an earlier grant.
    public let isCurrent: Bool?
    public let lastActiveAt: String
    public let lastActiveIp: String?
    /// The applications and agents that have used the session, first joined first.
    public let participants: [ManagedSessionParticipant]
    /// The display value of the user or agent the session belongs to. Never set on the user's own sessions.
    public let subjectDisplayName: String?
    /// The ID of the user or agent the session belongs to.
    public let subjectId: String
    /// Whom the session belongs to. `nil` when the user or agent cannot be found.
    public let subjectType: ManagedSessionSubjectType?
    public let type: ManagedSessionType
    /// The User-Agent of the client that created the session, as that client sent it. Show it as plain text
    /// only.
    public let userAgent: String?

    public init(
        absoluteExpiresAt: String? = nil,
        authenticatedAt: String,
        createdAt: String,
        creationIp: String? = nil,
        id: String,
        idleExpiresAt: String? = nil,
        isCurrent: Bool? = nil,
        lastActiveAt: String,
        lastActiveIp: String? = nil,
        participants: [ManagedSessionParticipant] = [],
        subjectDisplayName: String? = nil,
        subjectId: String,
        subjectType: ManagedSessionSubjectType? = nil,
        type: ManagedSessionType,
        userAgent: String? = nil
    ) {
        self.absoluteExpiresAt = absoluteExpiresAt
        self.authenticatedAt = authenticatedAt
        self.createdAt = createdAt
        self.creationIp = creationIp
        self.id = id
        self.idleExpiresAt = idleExpiresAt
        self.isCurrent = isCurrent
        self.lastActiveAt = lastActiveAt
        self.lastActiveIp = lastActiveIp
        self.participants = participants
        self.subjectDisplayName = subjectDisplayName
        self.subjectId = subjectId
        self.subjectType = subjectType
        self.type = type
        self.userAgent = userAgent
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        absoluteExpiresAt = try container.decodeIfPresent(String.self, forKey: .absoluteExpiresAt)
        authenticatedAt = try container.decode(String.self, forKey: .authenticatedAt)
        createdAt = try container.decode(String.self, forKey: .createdAt)
        creationIp = try container.decodeIfPresent(String.self, forKey: .creationIp)
        id = try container.decode(String.self, forKey: .id)
        idleExpiresAt = try container.decodeIfPresent(String.self, forKey: .idleExpiresAt)
        isCurrent = try container.decodeIfPresent(Bool.self, forKey: .isCurrent)
        lastActiveAt = try container.decode(String.self, forKey: .lastActiveAt)
        lastActiveIp = try container.decodeIfPresent(String.self, forKey: .lastActiveIp)
        // An empty list the server leaves out reads as empty.
        participants = try container.decodeIfPresent([ManagedSessionParticipant].self, forKey: .participants) ?? []
        subjectDisplayName = try container.decodeIfPresent(String.self, forKey: .subjectDisplayName)
        subjectId = try container.decode(String.self, forKey: .subjectId)
        subjectType = try container.decodeIfPresent(ManagedSessionSubjectType.self, forKey: .subjectType)
        type = try container.decode(ManagedSessionType.self, forKey: .type)
        userAgent = try container.decodeIfPresent(String.self, forKey: .userAgent)
    }
}

/// One page of sessions.
public struct ManagedSessionListResponse: Codable {
    public let totalResults: Int
    public let startIndex: Int
    public let count: Int
    public let sessions: [ManagedSession]
    public let links: [ApiPaginationLink]?

    public init(
        totalResults: Int,
        startIndex: Int,
        count: Int,
        sessions: [ManagedSession],
        links: [ApiPaginationLink]? = nil
    ) {
        self.totalResults = totalResults
        self.startIndex = startIndex
        self.count = count
        self.sessions = sessions
        self.links = links
    }
}

/// The sessions a revocation ended, each with what revoking it did for each of its applications. Empty when
/// there was nothing to revoke.
public struct ManagedSessionRevocationResponse: Codable, Equatable, EmptyBodyDecodable {
    public let sessions: [ManagedSession]

    public init(sessions: [ManagedSession] = []) {
        self.sessions = sessions
    }

    static var emptyBody: ManagedSessionRevocationResponse { ManagedSessionRevocationResponse() }
}
