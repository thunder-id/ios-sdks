// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation
import ThunderID

/// Reactive auth state for SwiftUI views. Held as @StateObject in ThunderIDProvider.
@MainActor
public final class ThunderIDState: ObservableObject {
    @Published public private(set) var user: User?
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var isInitialized: Bool = false
    @Published public private(set) var error: String?
    /// The project the app works in, chosen with ``ProjectSwitcher`` or ``setCurrentProject(_:)``. It is
    /// client-side context, not a sign-in: tokens do not change with it. Only applications and agents
    /// take a project: ``ApplicationList`` and ``AgentList`` list the project's, and ``ApplicationCreate``
    /// and ``AgentCreate`` create in it when the app passes no organization unit. Kept per vendor in
    /// `UserDefaults`, beside the chosen locale.
    @Published public private(set) var currentProject: Project?

    public let client: ThunderIDClient
    public let i18n: ThunderIDI18n
    /// Coordinates refetching between the management queries and mutations built from this state.
    public let invalidator = ResourceInvalidator()

    /// Mirrors ``ThunderIDConfig/fetchUserProfile``.
    public private(set) var fetchUserProfileEnabled: Bool = true

    /// Cached `GET /users/me/meta` result, shared by every mounted view that needs the user type
    /// schema or the self-service flows (e.g. `UserProfile` and `ChangeCredential`), so a screen that
    /// mounts several of them issues one request instead of one per view.
    private var userMeta: UsersMeMetaResponse?
    private var metaTask: Task<UsersMeMetaResponse, Error>?
    /// Advanced by `refresh()`, so a read started before it neither caches its answer nor clears a newer task.
    private var metaGeneration = 0
    /// Where ``currentProject`` is kept, once the vendor is known. `nil` keeps it in memory only.
    private var currentProjectStorageKey: String?

    public var isSignedIn: Bool { user != nil }

    init(client: ThunderIDClient, i18n: ThunderIDI18n) {
        self.client = client
        self.i18n = i18n
    }

    func initialize(config: ThunderIDConfig) async {
        isLoading = true
        defer { isLoading = false }
        fetchUserProfileEnabled = config.fetchUserProfile
        restoreCurrentProject(storageKey: "\(config.vendor)_current_project")
        do {
            _ = try await client.initialize(config: config)
            // A session that ends elsewhere, which only sign-in on a backend reports, clears the user.
            client.onSignOut { [weak self] in
                Task { @MainActor in self?.user = nil }
            }
            let signedIn = await (try? client.isSignedIn()) ?? false
            if signedIn {
                user = try? await client.getUser()
                if fetchUserProfileEnabled { launchUserProfileSync() }
            }
            isInitialized = true
            error = nil
        } catch {
            self.error = error.localizedDescription
            isInitialized = true
        }
    }

    /// Refreshes sign-in state (call after signIn/signOut).
    public func refresh() async {
        guard isInitialized else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let signedIn = try await client.isSignedIn()
            user = signedIn ? try await client.getUser() : nil
            userMeta = nil
            metaTask = nil
            metaGeneration += 1
            if signedIn && fetchUserProfileEnabled { launchUserProfileSync() }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Returns the cached user type schema, fetching it once on first access. Concurrent callers
    /// during that first fetch share the same in-flight request rather than issuing their own.
    public func getUserSchema() async throws -> [String: AttributeSchema] {
        try await getUserMeta().schema
    }

    /// Returns the cached self-service flows the server names, from the same request as the schema.
    public func getSelfFlows() async throws -> SelfFlows {
        try await getUserMeta().flows
    }

    private func getUserMeta() async throws -> UsersMeMetaResponse {
        if let userMeta { return userMeta }
        if let metaTask { return try await metaTask.value }
        let generation = metaGeneration
        let task = Task { try await client.getUserMeta() }
        metaTask = task
        defer { if metaGeneration == generation { metaTask = nil } }
        let meta = try await task.value
        if metaGeneration == generation { userMeta = meta }
        return meta
    }

    /// Merges `profile`'s attributes into `user`'s claims and syncs the client's cache to match.
    func mergeUserProfile(_ profile: ThunderID.UserProfile) {
        guard let current = user else { return }
        let merged = User(claims: current.claims.merging(profile.attributes) { _, new in new })
        user = merged
        client.setCachedUser(merged)
    }

    private func launchUserProfileSync() {
        Task {
            guard let profile = try? await client.getUserProfile() else { return }
            mergeUserProfile(profile)
        }
    }

    /// Sets the project the app works in, or clears it with `nil`, and keeps the choice for the next
    /// launch. It changes no token: only what the components default to.
    public func setCurrentProject(_ project: Project?) {
        currentProject = project
        guard let key = currentProjectStorageKey else { return }
        if let project, let data = try? JSONEncoder().encode(project) {
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    func restoreCurrentProject(storageKey: String) {
        currentProjectStorageKey = storageKey
        guard currentProject == nil, let data = UserDefaults.standard.data(forKey: storageKey) else { return }
        currentProject = try? JSONDecoder().decode(Project.self, from: data)
    }

    /// Switches the active UI locale.
    public func setLocale(_ locale: String) {
        i18n.setLocale(locale)
    }
}
