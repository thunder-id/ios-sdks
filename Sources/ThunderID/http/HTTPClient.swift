// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation
import os

/// Performs HTTP requests against the ThunderID server. Enforces HTTPS and log sanitization (spec §11.5–11.6).
final class HTTPClient {
    private static let logger = Logger(subsystem: "dev.thunderid.sdk", category: "HTTPClient")
    /// Where path requests go. `nil` when the configuration has no `baseUrl`: a path request then fails
    /// without being sent, and only absolute URLs, such as the ones a discovery document names, are reached.
    private let baseUrl: String?
    private let session: URLSession
    private var accessTokenProvider: (() async throws -> String)?
    private var transport: Transport?
    /// Sees every request this client sends and how it ended, except the SDK's own sign-in, token, refresh,
    /// sign-out and flow requests, which pass `observe: false`. It cannot throw, and nothing it does reaches
    /// the request.
    var requestObserver: HTTPRequestObserver?

    /// Sends a request on the client's behalf and returns the response whatever its status. The fetcher
    /// is the caller's own transport for the request, when it passed one, and the flag says whether the
    /// request observer sees it.
    typealias Transport = (URLRequest, ThunderIDFetcher?, Bool) async throws -> (Data, HTTPURLResponse)

    /// - Parameter pinnedHostUrl: The URL whose host the default session applies the loopback rules to
    ///   when there is no `baseUrl`, such as the discovery URL.
    init(baseUrl: String?, session: URLSession? = nil, pinnedHostUrl: String? = nil) {
        self.baseUrl = baseUrl
        self.session = session ?? LocalhostPinnedURLSession.make(for: baseUrl ?? pinnedHostUrl ?? "")
    }

    /// `path` under `baseUrl`. Throws, before any request, when there is no `baseUrl` to address.
    func requireURL(forPath path: String) throws -> URL {
        guard let baseUrl else {
            let resource = path.split(separator: "?", maxSplits: 1).first.map(String.init) ?? path
            throw ThunderIDConfig.missingBaseUrl(for: "a request to `\(resource)`")
        }
        guard let url = URL(string: baseUrl + path) else {
            throw ThunderIDError(code: .invalidConfiguration, message: "Invalid URL: \(baseUrl)\(path)")
        }
        return url
    }

    func setAccessTokenProvider(_ provider: @escaping () async throws -> String) {
        accessTokenProvider = provider
    }

    /// Replaces how requests leave the client. When sign-in runs on a backend, every request goes
    /// through it.
    func setTransport(_ transport: @escaping Transport) {
        self.transport = transport
    }

    func get<T: Decodable>(path: String, requiresAuth: Bool = true) async throws -> T {
        let request = try await buildRequest(method: "GET", path: path, body: nil, requiresAuth: requiresAuth)
        return try await perform(request)
    }

    /// `GET` an absolute URL, such as an endpoint the server's metadata advertises on another path or host.
    func get<T: Decodable>(url: URL, requiresAuth: Bool = true) async throws -> T {
        let request = try await buildRequest(method: "GET", url: url, body: nil, requiresAuth: requiresAuth)
        return try await perform(request)
    }

    /// Set `isSensitive` for a request or response that can carry a credential: neither body is then logged.
    /// Clear `observe` for the SDK's own sign-in and flow requests, which the request observer never sees.
    func post<T: Decodable>(
        path: String,
        body: [String: Any],
        requiresAuth: Bool = true,
        headers: [String: String] = [:],
        isSensitive: Bool = false,
        observe: Bool = true
    ) async throws -> T {
        var request = try await buildRequest(
            method: "POST",
            path: path,
            body: body,
            requiresAuth: requiresAuth,
            isSensitive: isSensitive
        )
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        return try await perform(request, isSensitive: isSensitive, observe: observe)
    }

    /// Posts `form` to an OAuth endpoint under `baseUrl`, `application/x-www-form-urlencoded` as RFC 6749 and
    /// RFC 7009 require and the server reads. No access token is attached, and neither body is logged: both
    /// can carry a credential (a code, a refresh token, a subject token). These are the SDK's own token
    /// requests, so the request observer never sees them.
    func postForm<T: Decodable>(path: String, form: [(String, String)]) async throws -> T {
        try await postForm(url: try requireURL(forPath: path), form: form)
    }

    /// ``postForm(path:form:)`` to an absolute URL, such as the token endpoint the server's metadata advertises.
    func postForm<T: Decodable>(url: URL, form: [(String, String)]) async throws -> T {
        guard url.scheme == "https" else {
            throw ThunderIDError(code: .invalidConfiguration, message: "OAuth endpoint URL must use HTTPS")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.assumesHTTP3Capable = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(ThunderIDClient.formEncode(form).utf8)
        return try await perform(request, isSensitive: true, observe: false)
    }

    func put<T: Decodable>(
        path: String,
        body: [String: Any],
        requiresAuth: Bool = true,
        headers: [String: String] = [:]
    ) async throws -> T {
        var request = try await buildRequest(method: "PUT", path: path, body: body, requiresAuth: requiresAuth)
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        return try await perform(request)
    }

    func delete(path: String, requiresAuth: Bool = true) async throws {
        let request = try await buildRequest(method: "DELETE", path: path, body: nil, requiresAuth: requiresAuth)
        let _: EmptyResponse = try await perform(request)
    }

    /// Sends an authenticated request to an absolute URL, which may live on a different host from `baseUrl`.
    /// When `fetcher` is set it replaces the `URLSession` transport for this request; the access token is
    /// already attached to the request it receives. Set `isSensitive` for a request or response that can
    /// carry a credential, such as a secret value: its bodies are then never logged. Clear `requiresAuth`
    /// for a public endpoint: no access token is attached then, so no sign-in is needed. Clear `observe` for
    /// a flow execution, which the request observer never sees.
    func send<T: Decodable>(
        method: String,
        url: URL,
        body: Data? = nil,
        isSensitive: Bool = false,
        requiresAuth: Bool = true,
        fetcher: ThunderIDFetcher? = nil,
        observe: Bool = true
    ) async throws -> T {
        let request = try await authorizedRequest(method: method, url: url, body: body, requiresAuth: requiresAuth)
        debugLogRequest(request, body: nil)
        return try await perform(request, isSensitive: isSensitive, fetcher: fetcher, observe: observe)
    }

    /// Sends an authenticated request to an absolute URL and returns the response whatever its status,
    /// through the same transport as ``send(method:url:body:isSensitive:fetcher:)``. It logs neither the request nor
    /// the response, so a caller can report a refusal without the response body. Clear `observe` for the SDK's
    /// own flow requests, which the request observer never sees.
    func exchange(method: String, url: URL, body: Data?, observe: Bool = true) async throws -> (Data, HTTPURLResponse) {
        let request = try await authorizedRequest(method: method, url: url, body: body)
        if let transport {
            return try await transport(request, nil, observe)
        }
        return try await rawData(for: request, observe: observe)
    }

    private func authorizedRequest(
        method: String,
        url: URL,
        body: Data?,
        requiresAuth: Bool = true
    ) async throws -> URLRequest {
        guard url.scheme == "https" else {
            throw ThunderIDError(code: .invalidConfiguration, message: "Request URL must use HTTPS")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.assumesHTTP3Capable = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        if requiresAuth, let provider = accessTokenProvider {
            let token = try await provider()
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func buildRequest(
        method: String, path: String, body: [String: Any]?, requiresAuth: Bool, isSensitive: Bool = false
    ) async throws -> URLRequest {
        try await buildRequest(
            method: method,
            url: try requireURL(forPath: path),
            body: body,
            requiresAuth: requiresAuth,
            isSensitive: isSensitive
        )
    }

    private func buildRequest(
        method: String, url: URL, body: [String: Any]?, requiresAuth: Bool, isSensitive: Bool = false
    ) async throws -> URLRequest {
        guard url.scheme == "https" else {
            throw ThunderIDError(code: .invalidConfiguration, message: "baseUrl must use HTTPS")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        // HTTP/3 (QUIC) connections never invoke URLSessionDelegate's server-trust challenge,
        // so a self-signed dev cert always fails trust evaluation. Force HTTP/1.1 or HTTP/2
        // over TLS instead, which correctly routes through LocalhostPinnedURLSession's delegate.
        request.assumesHTTP3Capable = false
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        if requiresAuth, let provider = accessTokenProvider {
            let token = try await provider()
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        debugLogRequest(request, body: isSensitive ? nil : body)
        return request
    }

    private func perform<T: Decodable>(
        _ request: URLRequest,
        isSensitive: Bool = false,
        fetcher: ThunderIDFetcher? = nil,
        observe: Bool = true
    ) async throws -> T {
        let (data, response): (Data, HTTPURLResponse)
        if let transport {
            (data, response) = try await transport(request, fetcher, observe)
        } else {
            (data, response) = try await rawData(for: request, fetcher: fetcher, observe: observe)
        }
        debugLogResponse(response, data: isSensitive ? nil : data)
        return try handleResponse(response, data: data, isSensitive: isSensitive)
    }

    /// Sends `request` as it is and returns the response whatever its status. It logs neither the
    /// request nor the response, so it is safe for a request that carries a credential.
    ///
    /// - Parameter observe: Whether ``requestObserver`` sees it. Off for the SDK's own sign-in, token,
    ///   refresh, sign-out and flow requests, and for a hop of a request the caller reports itself once it
    ///   ends, such as a call the backend's proxy retries.
    func rawData(
        for request: URLRequest,
        fetcher: ThunderIDFetcher? = nil,
        observe: Bool = true
    ) async throws -> (Data, HTTPURLResponse) {
        let observer = observe ? requestObserver : nil
        let (data, response): (Data, URLResponse)
        do {
            if let fetcher {
                (data, response) = try await fetcher(request)
            } else {
                (data, response) = try await session.data(for: request)
            }
        } catch {
            observer?(request, .failed)
            let nsError = error as NSError
            let details = "\(nsError.domain)(\(nsError.code)): \(nsError.localizedDescription)"
            let urlStr = request.url?.absoluteString ?? ""
            debugLog("HTTP network error for \(request.httpMethod ?? "?") \(urlStr) -> \(details)")
            throw ThunderIDError(
                code: .networkError,
                message: "Network request failed: \(details)",
                underlyingError: error
            )
        }
        guard let http = response as? HTTPURLResponse else {
            observer?(request, .failed)
            throw ThunderIDError(code: .networkError, message: "Invalid response")
        }
        observer?(request, .response(http, data))
        return (data, http)
    }

    private func handleResponse<T: Decodable>(
        _ http: HTTPURLResponse,
        data: Data,
        isSensitive: Bool = false
    ) throws -> T {
        if (200...299).contains(http.statusCode) {
            return try decodeSuccess(data, isSensitive: isSensitive)
        }
        throw Self.failure(status: http.statusCode, data: data, isSensitive: isSensitive)
    }

    /// Maps a failed response to its error code, carrying the server's error envelope when the body is one.
    private static func failure(status: Int, data: Data, isSensitive: Bool = false) -> ThunderIDError {
        let serverError = ServerError.parse(data)
        let (code, message): (ThunderIDErrorCode, String)
        switch status {
        case 400:
            if !isSensitive {
                let rawBody = String(data: data, encoding: .utf8) ?? "<non-utf8>"
                print("[DEBUG][HTTPClient] 400 response body: \(rawBody)")
            }
            let msgBody = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let detail = msgBody?["message"] as? String ?? msgBody?["error_description"] as? String
            (code, message) = (.invalidInput, detail ?? "Bad request")
        case 401: (code, message) = (.authenticationFailed, "Unauthorized")
        case 403: (code, message) = (.forbidden, "Forbidden")
        case 404: (code, message) = (.notFound, "Not found")
        case 409: (code, message) = (.userAlreadyExists, "Conflict")
        case 500...599: (code, message) = (.serverError, "Server error: \(status)")
        default: (code, message) = (.unknownError, "Unexpected status: \(status)")
        }
        return ThunderIDError(code: code, message: message, serverError: serverError)
    }

    private func decodeSuccess<T: Decodable>(_ data: Data, isSensitive: Bool = false) throws -> T {
        if T.self == EmptyResponse.self {
            guard let result = EmptyResponse() as? T else {
                throw ThunderIDError(code: .unknownError, message: "Type mismatch")
            }
            return result
        }
        if let empty = T.self as? EmptyBodyDecodable.Type,
           data.allSatisfy({ $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }),
           let result = empty.emptyBody as? T {
            return result
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            if !isSensitive, let raw = String(data: data, encoding: .utf8) {
                debugLog("HTTP decode failure payload: \(raw)")
            }
            throw ThunderIDError(
                code: .unknownError,
                message: "Failed to decode response",
                underlyingError: error
            )
        }
    }
}

/// How a request ended, for a request observer.
enum HTTPRequestOutcome {
    /// A response came, whatever its status.
    case response(HTTPURLResponse, Data)
    /// No response came.
    case failed
}

/// Sees a request an ``HTTPClient`` sent and how it ended.
typealias HTTPRequestObserver = (URLRequest, HTTPRequestOutcome) -> Void

/// Marker type for a `204 No Content` (or otherwise empty-body) response. `decodeSuccess`
/// special-cases it so callers never try to JSON-decode an empty body.
struct EmptyResponse: Decodable {}

/// A response type that reads a `204 No Content`, or any other empty body, as ``emptyBody``.
protocol EmptyBodyDecodable: Decodable {
    static var emptyBody: Self { get }
}

private extension HTTPClient {
    func debugLogRequest(_ request: URLRequest, body: [String: Any]?) {
        #if DEBUG
        let method = request.httpMethod ?? "?"
        let url = request.url?.absoluteString ?? ""
        if let body {
            debugLog("HTTP request: \(method) \(url) body=\(body)")
        } else {
            debugLog("HTTP request: \(method) \(url)")
        }
        #endif
    }

    /// Logs the response status, and its body unless `data` is `nil` (a response that can hold a credential).
    func debugLogResponse(_ response: URLResponse, data: Data?) {
        #if DEBUG
        guard let http = response as? HTTPURLResponse else {
            debugLog("HTTP response: non-HTTP response")
            return
        }
        let preview = data.map { String(data: $0, encoding: .utf8) ?? "<non-utf8 body>" } ?? "<redacted>"
        debugLog("HTTP response: status=\(http.statusCode) body=\(preview)")
        #endif
    }

    func debugLog(_ message: String) {
        #if DEBUG
        // os.Logger rather than print(): the simulator's unified log (what Maestro's CI debug
        // artifact actually captures) never sees plain stdout from a simctl-launched process.
        // .debug()/.info() levels aren't persisted to the log store by default, only replayed to
        // an attached debugger, so a log pulled after the fact would never show them - .notice()
        // (Logger's default level) is what actually survives to `log show`/`log collect`.
        HTTPClient.logger.notice("\(message, privacy: .public)")
        #endif
    }
}
