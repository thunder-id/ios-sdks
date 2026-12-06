// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation
import ThunderID

/// Reactive wrappers over the management operations. Each accepts an optional `fetcher` that takes
/// precedence over `ThunderIDConfig.http.fetcher`.
public extension ThunderIDState {
    // MARK: - Applications

    func applicationsQuery(
        limit: Int? = nil,
        offset: Int? = nil,
        projectId: String? = nil,
        fetcher: ThunderIDFetcher? = nil
    ) -> ResourceQuery<ApplicationListResponse> {
        let client = client
        let key = listKey(ApplicationQueryKeys.applications, ["limit": limit, "offset": offset])
            + ["projectId=\(projectId ?? "")"]
        return query(key: key) {
            try await client.applications.list(limit: limit, offset: offset, projectId: projectId, fetcher: fetcher)
        }
    }

    func applicationQuery(id: String, fetcher: ThunderIDFetcher? = nil) -> ResourceQuery<Application> {
        let client = client
        return query(key: [ApplicationQueryKeys.application, id]) {
            try await client.applications.get(id: id, fetcher: fetcher)
        }
    }

    func createApplicationMutation(fetcher: ThunderIDFetcher? = nil)
        -> ResourceMutation<ApplicationRequest, Application> {
        let client = client
        return mutation(
            invalidating: { _ in [[ApplicationQueryKeys.applications]] },
            perform: { request in try await client.applications.create(request, fetcher: fetcher) }
        )
    }

    func updateApplicationMutation(fetcher: ThunderIDFetcher? = nil)
        -> ResourceMutation<(id: String, request: ApplicationRequest), Application> {
        let client = client
        return mutation(
            invalidating: { [[ApplicationQueryKeys.application, $0.id], [ApplicationQueryKeys.applications]] },
            perform: { input in try await client.applications.update(id: input.id, input.request, fetcher: fetcher) }
        )
    }

    /// Deletes an application. In `.flow` mode the configured application deletion flow runs instead.
    func deleteApplicationMutation(
        administrationMode: AdministrationMode = .native,
        fetcher: ThunderIDFetcher? = nil
    ) -> ResourceMutation<String, Void> {
        let client = client
        return mutation(
            invalidating: { _ in [[ApplicationQueryKeys.applications]] },
            perform: { id in
                try await client.applications.delete(id: id, administrationMode: administrationMode, fetcher: fetcher)
            }
        )
    }

    /// Gives an application a new client secret. The result carries the secret, which is the only time
    /// it can be read. See ``ApplicationsAPI/regenerateClientSecret(id:administrationMode:fetcher:)``.
    func regenerateClientSecretMutation(
        administrationMode: AdministrationMode = .native,
        fetcher: ThunderIDFetcher? = nil
    ) -> ResourceMutation<String, RegenerateClientSecretResult> {
        let client = client
        return mutation(
            invalidating: { [[ApplicationQueryKeys.application, $0]] },
            perform: { id in
                try await client.applications.regenerateClientSecret(
                    id: id,
                    administrationMode: administrationMode,
                    fetcher: fetcher
                )
            }
        )
    }

    // MARK: - Users

    func usersQuery(limit: Int? = nil, offset: Int? = nil, filter: String? = nil, fetcher: ThunderIDFetcher? = nil)
        -> ResourceQuery<ManagedUserListResponse> {
        let client = client
        let key = listKey(UserQueryKeys.users, ["limit": limit, "offset": offset]) + ["filter=\(filter ?? "")"]
        return query(key: key) {
            try await client.users.list(limit: limit, offset: offset, filter: filter, fetcher: fetcher)
        }
    }

    func userQuery(id: String, fetcher: ThunderIDFetcher? = nil) -> ResourceQuery<ManagedUser> {
        let client = client
        return query(key: [UserQueryKeys.user, id]) {
            try await client.users.get(id: id, fetcher: fetcher)
        }
    }

    func createUserMutation(fetcher: ThunderIDFetcher? = nil)
        -> ResourceMutation<CreateManagedUserRequest, ManagedUser> {
        let client = client
        return mutation(
            invalidating: { _ in [[UserQueryKeys.users]] },
            perform: { request in try await client.users.create(request, fetcher: fetcher) }
        )
    }

    func updateUserMutation(fetcher: ThunderIDFetcher? = nil)
        -> ResourceMutation<(id: String, request: UpdateManagedUserRequest), ManagedUser> {
        let client = client
        return mutation(
            invalidating: { [[UserQueryKeys.user, $0.id], [UserQueryKeys.users]] },
            perform: { input in try await client.users.update(id: input.id, input.request, fetcher: fetcher) }
        )
    }

    /// Deletes a user. In `.flow` mode the configured user deletion flow runs instead, revoking the
    /// user's grants and ending their sessions before the record goes.
    func deleteUserMutation(
        administrationMode: AdministrationMode = .native,
        fetcher: ThunderIDFetcher? = nil
    ) -> ResourceMutation<String, Void> {
        let client = client
        return mutation(
            invalidating: { _ in [[UserQueryKeys.users]] },
            perform: { id in
                try await client.users.delete(id: id, administrationMode: administrationMode, fetcher: fetcher)
            }
        )
    }

    /// The handle of the administrator-initiated verification flow the server configures, keyed by
    /// `flow` server-config key. Empty when none is set, in which case the send action is not offered.
    /// Reading it needs a token that may read the server configuration.
    func adminAttributeVerificationFlowQuery(
        fetcher: ThunderIDFetcher? = nil
    ) -> ResourceQuery<[AdministrationFlowConfigKey: String]> {
        let client = client
        return query(key: ["administration-flows", "attribute-verification"]) {
            try await client.administrationFlows.resolveHandles([.adminAttributeVerification], fetcher: fetcher)
        }
    }

    /// Sends a user a link to verify an attribute, through the administrator-initiated verification flow,
    /// then refetches the user. With no `handle`, it runs the handle the server configures.
    func sendUserAttributeVerificationMutation(
        handle: String? = nil,
        fetcher: ThunderIDFetcher? = nil
    ) -> ResourceMutation<(id: String, attribute: String), UserAttributeVerificationResult> {
        let client = client
        return mutation(
            invalidating: { [[UserQueryKeys.user, $0.id]] },
            perform: { input in
                try await client.users.sendAttributeVerification(
                    id: input.id,
                    attribute: input.attribute,
                    handle: handle,
                    fetcher: fetcher
                )
            }
        )
    }

    /// The handle of the administrator-initiated credential reset flow the server configures, keyed by
    /// `flow` server-config key. Empty when none is set, in which case the reset is not offered. Reading it
    /// needs a token that may read the server configuration.
    func adminCredentialResetFlowQuery(
        fetcher: ThunderIDFetcher? = nil
    ) -> ResourceQuery<[AdministrationFlowConfigKey: String]> {
        let client = client
        return query(key: ["administration-flows", "credential-reset"]) {
            try await client.administrationFlows.resolveHandles([.adminUserCredentialReset], fetcher: fetcher)
        }
    }

    /// Sends a user a link to set a new value for a credential, through the administrator-initiated reset
    /// flow, and returns the credential's name. With no `handle`, it runs the handle the server configures.
    func sendUserCredentialResetMutation(
        handle: String? = nil,
        fetcher: ThunderIDFetcher? = nil
    ) -> ResourceMutation<(id: String, credential: String), String> {
        let client = client
        return mutation(
            invalidating: { _ in [] },
            perform: { input in
                try await client.users.sendCredentialReset(
                    id: input.id,
                    credential: input.credential,
                    handle: handle,
                    fetcher: fetcher
                )
                return input.credential
            }
        )
    }

    // MARK: - Agents

    func agentsQuery(
        limit: Int? = nil,
        offset: Int? = nil,
        filter: String? = nil,
        projectId: String? = nil,
        fetcher: ThunderIDFetcher? = nil
    ) -> ResourceQuery<AgentListResponse> {
        let client = client
        let key = listKey(AgentQueryKeys.agents, ["limit": limit, "offset": offset])
            + ["filter=\(filter ?? "")", "projectId=\(projectId ?? "")"]
        return query(key: key) {
            try await client.agents.list(
                limit: limit,
                offset: offset,
                filter: filter,
                projectId: projectId,
                fetcher: fetcher
            )
        }
    }

    func agentQuery(id: String, fetcher: ThunderIDFetcher? = nil) -> ResourceQuery<Agent> {
        let client = client
        return query(key: [AgentQueryKeys.agent, id]) {
            try await client.agents.get(id: id, fetcher: fetcher)
        }
    }

    func createAgentMutation(fetcher: ThunderIDFetcher? = nil) -> ResourceMutation<CreateAgentRequest, Agent> {
        let client = client
        return mutation(
            invalidating: { _ in [[AgentQueryKeys.agents]] },
            perform: { request in try await client.agents.create(request, fetcher: fetcher) }
        )
    }

    func updateAgentMutation(fetcher: ThunderIDFetcher? = nil)
        -> ResourceMutation<(id: String, request: UpdateAgentRequest), Agent> {
        let client = client
        return mutation(
            invalidating: { [[AgentQueryKeys.agent, $0.id], [AgentQueryKeys.agents]] },
            perform: { input in try await client.agents.update(id: input.id, input.request, fetcher: fetcher) }
        )
    }

    func deleteAgentMutation(fetcher: ThunderIDFetcher? = nil) -> ResourceMutation<String, Void> {
        let client = client
        return mutation(
            invalidating: { _ in [[AgentQueryKeys.agents]] },
            perform: { id in try await client.agents.delete(id: id, fetcher: fetcher) }
        )
    }
}

extension ThunderIDState {
    func query<Value>(key: [String], fetch: @escaping () async throws -> Value) -> ResourceQuery<Value> {
        ResourceQuery(key: key, invalidator: invalidator, fetch: fetch)
    }

    func mutation<Input, Output>(
        invalidating keys: @escaping (Input) -> [[String]],
        perform: @escaping (Input) async throws -> Output
    ) -> ResourceMutation<Input, Output> {
        ResourceMutation(invalidator: invalidator, invalidatedKeys: keys, perform: perform)
    }

    /// Builds a list query key: the collection key, then each parameter in name order.
    func listKey(_ collection: String, _ params: [String: Int?]) -> [String] {
        [collection] + params.keys.sorted().map { name in
            "\(name)=\(params[name].flatMap { $0 }.map(String.init) ?? "")"
        }
    }
}
