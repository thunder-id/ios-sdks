// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

@testable import ThunderID
import XCTest

/// `baseUrl` is optional when `endpoints.wellKnown` names the discovery document of a standard OpenID Connect
/// provider: redirect sign-in takes every endpoint from that document, and whatever addresses the ThunderID
/// server by `baseUrl` fails with a configuration error without sending a request.
final class OptionalBaseUrlTests: OAuthTestCase {
    private let issuer = "https://idp.example.com/t/acme/oauth2/token"
    private let wellKnownPath = "/t/acme/oauth2/token/.well-known/openid-configuration"
    private var wellKnown: String { "https://idp.example.com" + wellKnownPath }
    private let signingKey = TestSigningKey()

    /// The requests this suite's clients sent. `StubBackend` is shared by every suite, and a client that signs
    /// in on a backend (`https://app.example.com` in the backend suites) reads and polls its session in a
    /// task that can outlive its own test, so one of those requests can be recorded while a test here runs.
    private var requests: [StubBackend.Recorded] {
        StubBackend.requests.filter { $0.request.url?.host != "app.example.com" }
    }

    private func makeProviderClient(
        endpoints: ThunderIDEndpoints? = nil,
        telemetry: TelemetryConfig? = nil
    ) async throws {
        let config = ThunderIDConfig(
            clientId: "client-1",
            scopes: ["openid", "profile"],
            afterSignInUrl: "myapp://callback",
            endpoints: endpoints ?? .init(wellKnown: wellKnown),
            telemetry: telemetry
        )
        client = ThunderIDClient()
        _ = try await client.initialize(config: config, storage: storage, session: StubBackend.makeSession())
    }

    /// Metadata naming `issuer`, with every endpoint under `https://login.example.com/acme`.
    private func metadata(omitting omitted: String? = nil) -> String {
        var fields: [String: String] = [
            "issuer": issuer,
            "authorization_endpoint": "https://login.example.com/acme/authorize",
            "token_endpoint": "https://login.example.com/acme/token",
            "jwks_uri": "https://login.example.com/acme/jwks",
            "userinfo_endpoint": "https://login.example.com/acme/userinfo",
            "revocation_endpoint": "https://login.example.com/acme/revoke"
        ]
        if let omitted { fields[omitted] = nil }
        let data = (try? JSONSerialization.data(withJSONObject: fields)) ?? Data()
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    private func assertThrows(
        _ code: ThunderIDErrorCode,
        naming fragments: [String],
        file: StaticString = #filePath,
        line: UInt = #line,
        _ body: () async throws -> Void
    ) async {
        do {
            try await body()
            XCTFail("Expected \(code.rawValue)", file: file, line: line)
        } catch {
            let thrown = error as? ThunderIDError
            XCTAssertEqual(thrown?.code, code, "\(error)", file: file, line: line)
            for fragment in fragments {
                XCTAssertTrue(thrown?.message.contains(fragment) == true, "\(error)", file: file, line: line)
            }
        }
    }

    // MARK: - Initialization

    func testTheConfigurationNeedsNoBaseUrl() {
        XCTAssertNil(ThunderIDConfig(clientId: "client-1").baseUrl)
        XCTAssertEqual(ThunderIDConfig(baseUrl: base, clientId: "client-1").baseUrl, base)
    }

    /// AC4.6d: neither `baseUrl` nor `endpoints.wellKnown`.
    func testInitializationFailsBeforeAnyRequestWithNeitherBaseUrlNorWellKnown() async {
        for baseUrl in [nil, ""] {
            let config = ThunderIDConfig(baseUrl: baseUrl, clientId: "client-1")
            await assertThrows(.invalidConfiguration, naming: ["baseUrl", "endpoints.wellKnown"]) {
                _ = try await ThunderIDClient().initialize(
                    config: config,
                    storage: self.storage,
                    session: StubBackend.makeSession()
                )
            }
        }
        XCTAssertTrue(requests.isEmpty)
    }

    func testABaseUrlThatIsSetMustStillUseHttps() async {
        let config = ThunderIDConfig(
            baseUrl: "http://id.example.com",
            clientId: "client-1",
            endpoints: .init(wellKnown: wellKnown)
        )
        await assertThrows(.invalidConfiguration, naming: ["baseUrl must use HTTPS"]) {
            _ = try await ThunderIDClient().initialize(config: config, storage: self.storage)
        }
    }

    func testAWellKnownThatIsNotHttpsIsRefusedWithoutABaseUrl() async {
        let config = ThunderIDConfig(
            clientId: "client-1",
            endpoints: .init(wellKnown: "http://idp.example.com/.well-known/openid-configuration")
        )
        await assertThrows(.invalidConfiguration, naming: ["endpoints.wellKnown"]) {
            _ = try await ThunderIDClient().initialize(config: config, storage: self.storage)
        }
    }

    func testSignInOnABackendNeedsABaseUrl() async {
        let config = ThunderIDConfig(
            clientId: "client-1",
            endpoints: .init(wellKnown: wellKnown, backend: .init())
        )
        await assertThrows(.invalidConfiguration, naming: ["baseUrl", "endpoints.backend"]) {
            _ = try await ThunderIDClient().initialize(
                config: config,
                storage: self.storage,
                session: StubBackend.makeSession()
            )
        }
        XCTAssertTrue(requests.isEmpty)
    }

    // MARK: - Redirect sign-in

    /// AC4.6c: no `baseUrl` and an HTTPS `endpoints.wellKnown`.
    func testTheSignInUsesTheEndpointsTheDocumentAdvertises() async throws {
        try await makeProviderClient()
        XCTAssertTrue(requests.isEmpty)
        StubBackend.reply(wellKnownPath, metadata())
        let idToken = signingKey.idToken([
            "iss": issuer,
            "sub": "u1",
            "aud": "client-1",
            "exp": Date().timeIntervalSince1970 + 300
        ])
        let token: [String: Any] = [
            "access_token": Self.jwt([:]),
            "token_type": "Bearer",
            "id_token": idToken,
            "refresh_token": "r1"
        ]
        let tokenData = try JSONSerialization.data(withJSONObject: token)
        StubBackend.reply("/acme/jwks", signingKey.jwksJSON)
        StubBackend.reply("/acme/token", String(data: tokenData, encoding: .utf8) ?? "{}")
        StubBackend.reply("/acme/userinfo", #"{"sub":"u1"}"#)
        StubBackend.reply("/acme/revoke", "{}")

        let url = try await client.signInURL()
        let user = try await client.handleRedirectCallback(url: URL(string: "myapp://callback?code=c1")!)

        XCTAssertEqual(url.host, "login.example.com")
        XCTAssertEqual(url.path, "/acme/authorize")
        XCTAssertEqual(user.sub, "u1")
        XCTAssertEqual(form(StubBackend.requests(to: "/acme/token").first)["code"], "c1")
        XCTAssertEqual(StubBackend.requests(to: "/acme/jwks").count, 1)
        XCTAssertEqual(StubBackend.requests(to: "/acme/userinfo").count, 1)
        XCTAssertEqual(StubBackend.requests(to: wellKnownPath).count, 1)

        _ = try await client.signOut()

        XCTAssertEqual(form(StubBackend.requests(to: "/acme/revoke").first)["token"], "r1")
        let hosts = Set(requests.compactMap { $0.request.url?.host })
        XCTAssertEqual(hosts, ["idp.example.com", "login.example.com"])
    }

    func testAnIDTokenFromAnotherIssuerIsRejected() async throws {
        try await makeProviderClient()
        StubBackend.reply(wellKnownPath, metadata())
        let idToken = signingKey.idToken([
            "iss": "https://login.example.com/acme",
            "sub": "u1",
            "aud": "client-1",
            "exp": Date().timeIntervalSince1970 + 300
        ])
        let token: [String: Any] = ["access_token": Self.jwt([:]), "token_type": "Bearer", "id_token": idToken]
        let tokenData = try JSONSerialization.data(withJSONObject: token)
        StubBackend.reply("/acme/jwks", signingKey.jwksJSON)
        StubBackend.reply("/acme/token", String(data: tokenData, encoding: .utf8) ?? "{}")

        _ = try await client.signInURL()
        await assertThrows(.authenticationFailed) {
            _ = try await self.client.handleRedirectCallback(url: URL(string: "myapp://callback?code=c1")!)
        }
    }

    func testADocumentThatCannotBeReadFailsTheSignInNamingTheDiscoveryUrl() async throws {
        try await makeProviderClient()
        StubBackend.reply(wellKnownPath, status: 404, "")

        await assertThrows(.serverError, naming: [wellKnown, "baseUrl"]) {
            _ = try await self.client.signInURL()
        }
        XCTAssertEqual(requests.map(\.path), [wellKnownPath])
    }

    func testADocumentThatCannotBeReadFailsTheCodeExchangeWithoutATokenRequest() async throws {
        try await makeProviderClient()
        // The stub answers the first read, then fails every later one.
        StubBackend.reply(wellKnownPath, metadata())
        StubBackend.reply(wellKnownPath, status: 500, "")
        _ = try await client.signInURL()
        client.cachedServerMetadata = nil

        await assertThrows(.serverError, naming: [wellKnown]) {
            _ = try await self.client.handleRedirectCallback(url: URL(string: "myapp://callback?code=c1")!)
        }
        XCTAssertTrue(requests.allSatisfy { $0.path == self.wellKnownPath })
    }

    func testAnEndpointTheDocumentLeavesOutIsNotDerived() async throws {
        try await makeProviderClient()
        StubBackend.reply(wellKnownPath, metadata(omitting: "token_endpoint"))
        _ = try await client.signInURL()

        await assertThrows(.endpointNotAdvertised, naming: [wellKnown, "/oauth2/token"]) {
            _ = try await self.client.handleRedirectCallback(url: URL(string: "myapp://callback?code=c1")!)
        }
        XCTAssertEqual(requests.map(\.path), [wellKnownPath])
    }

    func testTheSynchronousSignInUrlNeedsTheDocumentReadFirst() async throws {
        try await makeProviderClient()

        await assertThrows(.unsupportedOperation, naming: [wellKnown, "signInURL(options:)"]) {
            _ = try self.client.buildSignInURL()
        }
        XCTAssertTrue(requests.isEmpty)

        StubBackend.reply(wellKnownPath, metadata())
        _ = try await client.signInURL()
        XCTAssertEqual(try client.buildSignInURL().path, "/acme/authorize")
    }

    func testASignInBoundedToAnOrganizationUnitNeedsABaseUrl() async throws {
        try await makeProviderClient()
        StubBackend.reply(wellKnownPath, metadata())

        await assertThrows(.invalidConfiguration, naming: ["baseUrl"]) {
            _ = try await self.client.signInURL(options: SignInOptions(organizationUnitId: "ou-1"))
        }
    }

    // MARK: - Operations that address the ThunderID server

    func testServerAddressedOperationsFailWithoutARequest() async throws {
        try await makeProviderClient()
        try storeSession(["sub": "u1"])
        let operations: [(String, () async throws -> Void)] = [
            ("getUserProfile", { _ = try await self.client.getUserProfile() }),
            ("getUserSchema", { _ = try await self.client.getUserSchema() }),
            ("updateUserProfile", { _ = try await self.client.updateUserProfile(payload: ["name": "A"]) }),
            ("updateUserCredentials", { try await self.client.updateUserCredentials(newValue: "secret") }),
            ("getFlowMeta", { _ = try await self.client.getFlowMeta(applicationId: "app-1") }),
            ("signIn", {
                _ = try await self.client.signIn(
                    payload: EmbeddedSignInPayload(),
                    request: EmbeddedFlowRequestConfig(applicationId: "app-1", flowType: .authentication)
                )
            }),
            ("signUp", { _ = try await self.client.signUp() }),
            ("getMeAgents", { _ = try await self.client.getMeAgents() }),
            ("verifyDeviceCode", { _ = try await self.client.verifyDeviceCode(userCode: "ABCD-EFGH", applicationId: "app-1") }),
            ("users", { _ = try await self.client.users.list() }),
            ("roles", { _ = try await self.client.roles.list() }),
            ("httpRequest", {
                _ = try await self.client.httpRequest(URLRequest(url: URL(string: "https://idp.example.com/users")!))
            })
        ]

        for (name, operation) in operations {
            do {
                try await operation()
                XCTFail("\(name) should need a baseUrl")
            } catch {
                let thrown = error as? ThunderIDError
                XCTAssertEqual(thrown?.code, .invalidConfiguration, "\(name): \(error)")
                XCTAssertTrue(thrown?.message.contains("baseUrl") == true, "\(name): \(error)")
            }
        }
        XCTAssertTrue(requests.isEmpty)
    }

    func testAManagementCollectionWithItsOwnUrlNeedsNoBaseUrl() async throws {
        try await makeProviderClient(
            endpoints: .init(users: "https://api.example.com/users", wellKnown: wellKnown)
        )
        try storeSession(["sub": "u1"])
        StubBackend.reply("/users", #"{"totalResults":0,"startIndex":1,"count":0,"users":[]}"#)

        _ = try await client.users.list()

        XCTAssertEqual(StubBackend.requests(to: "/users").first?.request.url?.host, "api.example.com")
    }

    // MARK: - Telemetry

    func testTelemetryStartsWithoutABaseUrlAndNeverSendsTheAppToken() async throws {
        let telemetry = TelemetryConfig(endpoint: "https://telemetry.example.com/events")
        try await makeProviderClient(telemetry: telemetry)

        XCTAssertNotNil(client.telemetryClient)
        XCTAssertEqual(ThunderIDClient.telemetryApiBases(try client.getConfiguration()), [])
        let dependencies = ClientTelemetryDependencies(
            apiBases: [],
            baseUrl: nil,
            backend: false,
            vendor: "acme",
            claims: { nil },
            accessToken: { "app-token" }
        )
        let rule = ClientTelemetry.tokenRule(
            config: telemetry,
            endpoint: URL(string: "https://telemetry.example.com/events")!,
            dependencies: dependencies
        )
        let token = await rule()
        XCTAssertNil(token)
    }
}
