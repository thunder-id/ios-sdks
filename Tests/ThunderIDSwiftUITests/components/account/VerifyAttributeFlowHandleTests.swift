// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

@testable import ThunderID
@testable import ThunderIDSwiftUI
import XCTest

/// Which `SELF` flow `VerifyAttribute` starts: the app's handle, else the one `GET /users/me/meta` names,
/// else the shipped flow.
@MainActor
final class VerifyAttributeFlowHandleTests: XCTestCase {
    /// Answers `/users/me/meta` with `flows` (or `metaStatus`) and records the handles sent to `/flow/execute`.
    private final class Server: @unchecked Sendable {
        private let lock = NSLock()
        private var handles: [String] = []
        let flows: String
        let metaStatus: Int

        init(flows: String, metaStatus: Int) {
            self.flows = flows
            self.metaStatus = metaStatus
        }

        var startedHandles: [String] {
            lock.lock()
            defer { lock.unlock() }
            return handles
        }

        func answer(_ request: URLRequest) -> (HTTPURLResponse, Data) {
            var status = 200
            let body: String
            switch request.url?.path {
            case "/users/me/meta":
                status = metaStatus
                body = #"{"schema":{"email":{"type":"email"}},"flows":\#(flows)}"#
            case "/flow/execute":
                let sent = request.httpBody ?? request.httpBodyStream.map(Self.read) ?? Data()
                let json = (try? JSONSerialization.jsonObject(with: sent)) as? [String: Any]
                if let handle = json?["handle"] as? String {
                    lock.lock()
                    handles.append(handle)
                    lock.unlock()
                }
                body = #"{"executionId":"e","flowStatus":"INCOMPLETE","data":{"inputs":[]}}"#
            default:
                body = "{}"
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (response, Data(body.utf8))
        }

        private static func read(_ stream: InputStream) -> Data {
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1024)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                guard count > 0 else { break }
                data.append(buffer, count: count)
            }
            return data
        }
    }

    override func tearDown() {
        MockURLProtocol.reset()
        super.tearDown()
    }

    private func engine(
        serving server: Server,
        flowHandle: String?
    ) async throws -> VerifyAttributeEngine {
        let storage = InMemoryStorageAdapter()
        storage.store(key: "thunder.access_token", value: "user-token")
        let client = ThunderIDClient()
        _ = try await client.initialize(
            config: ThunderIDConfig(baseUrl: "https://localhost:8090", clientId: "c"),
            storage: storage,
            session: MockURLProtocol.makeSession()
        )
        MockURLProtocol.handler = { server.answer($0) }
        let thunderState = ThunderIDState(client: client, i18n: ThunderIDI18n())
        return .live(thunderState, attribute: "email", flowHandle: flowHandle)
    }

    private func start(flows: String, flowHandle: String?) async throws -> (VerifyAttributeState, Server) {
        let server = Server(flows: flows, metaStatus: 200)
        let state = VerifyAttributeState(attribute: "email", attributeDisplayName: nil)
        state.engine = try await engine(serving: server, flowHandle: flowHandle)
        await state.start()
        return (state, server)
    }

    func testStartsTheFlowTheServerNamesWhenTheAppNamesNone() async throws {
        let (state, server) = try await start(
            flows: #"{"attributeVerification":{"handle":"email-link"}}"#,
            flowHandle: nil
        )

        XCTAssertEqual(state.phase, .active)
        XCTAssertEqual(server.startedHandles, ["email-link"])
        XCTAssertEqual(MockURLProtocol.requestCount(forPath: "/users/me/meta"), 1)
    }

    func testStartsTheFlowTheAppNamesOverTheServers() async throws {
        let (_, server) = try await start(
            flows: #"{"attributeVerification":{"handle":"email-link"}}"#,
            flowHandle: "app-flow"
        )

        XCTAssertEqual(server.startedHandles, ["app-flow"])
    }

    func testStartsTheShippedFlowWhenTheServerNamesNone() async throws {
        let (_, server) = try await start(flows: "{}", flowHandle: nil)

        XCTAssertEqual(server.startedHandles, [AttributeVerification.defaultFlowHandle])
    }

    func testABlankAppHandleCountsAsNone() async throws {
        let (_, server) = try await start(
            flows: #"{"attributeVerification":{"handle":"email-link"}}"#,
            flowHandle: " "
        )

        XCTAssertEqual(server.startedHandles, ["email-link"])
    }

    func testAFailedFlowsReadStartsNoFlow() async throws {
        let server = Server(flows: "{}", metaStatus: 500)
        let engine = try await engine(serving: server, flowHandle: nil)

        do {
            _ = try await engine.start()
            XCTFail("Expected the start to throw when /users/me/meta fails")
        } catch {}
        XCTAssertEqual(MockURLProtocol.requestCount(forPath: "/flow/execute"), 0)
    }

    func testAnAppHandleNeedsNoFlowsRead() async throws {
        let server = Server(flows: "{}", metaStatus: 200)
        let engine = try await engine(serving: server, flowHandle: "app-flow")

        _ = try await engine.start()

        XCTAssertEqual(MockURLProtocol.requestCount(forPath: "/users/me/meta"), 0)
        XCTAssertEqual(server.startedHandles, ["app-flow"])
    }
}
