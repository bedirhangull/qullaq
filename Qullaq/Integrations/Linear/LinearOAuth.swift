//
//  LinearOAuth.swift
//  Qullaq
//
//  OAuth 2.0 authorization-code flow with PKCE (S256) for Linear, finished through a
//  loopback HTTP listener on localhost:53682 (RFC 8252). The browser the user is
//  already signed in to Linear with does the login; Qullaq only sees the code.
//

import CryptoKit
import Foundation
import Network

enum LinearOAuthConfig {
    static let authorizeURL = URL(string: "https://linear.app/oauth/authorize")!
    static let tokenURL = URL(string: "https://api.linear.app/oauth/token")!
    static let port: UInt16 = 53682
    static let callbackPath = "/callback"
    static let redirectURI = "http://localhost:53682/callback"
    static let scope = "read,comments:create,issues:create"
    static let timeout: TimeInterval = 180
}

struct PKCE: Sendable {
    let verifier: String
    let challenge: String

    init() {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var generator = SystemRandomNumberGenerator()
        verifier = String((0..<64).map { _ in alphabet[Int(generator.next(upperBound: UInt64(alphabet.count)))] })
        challenge = PKCE.challenge(for: verifier)
    }

    static func challenge(for verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncodedString()
    }

    static func randomState() -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URLEncodedString()
    }
}

extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

struct LinearTokenResponse: Decodable, Sendable {
    var accessToken: String
    var tokenType: String?
    var expiresIn: Double?
    var scope: String?
    var refreshToken: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case scope
        case refreshToken = "refresh_token"
    }
}

enum LinearOAuth {
    static func authorizationURL(clientID: String, pkce: PKCE, state: String) -> URL {
        var components = URLComponents(url: LinearOAuthConfig.authorizeURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: LinearOAuthConfig.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: LinearOAuthConfig.scope),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        return components.url!
    }

    static func exchangeCode(_ code: String, clientID: String, clientSecret: String?, verifier: String) async throws -> LinearTokenResponse {
        var fields = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": LinearOAuthConfig.redirectURI,
            "client_id": clientID,
            "code_verifier": verifier,
        ]
        if let clientSecret, !clientSecret.isEmpty { fields["client_secret"] = clientSecret }
        return try await postToken(fields)
    }

    static func refresh(_ refreshToken: String, clientID: String, clientSecret: String?) async throws -> LinearTokenResponse {
        var fields = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": clientID,
        ]
        if let clientSecret, !clientSecret.isEmpty { fields["client_secret"] = clientSecret }
        return try await postToken(fields)
    }

    static func formEncode(_ fields: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let body = fields
            .sorted { $0.key < $1.key }
            .map { key, value in
                let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
                let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                return "\(k)=\(v)"
            }
            .joined(separator: "&")
        return Data(body.utf8)
    }

    private static func postToken(_ fields: [String: String]) async throws -> LinearTokenResponse {
        var request = URLRequest(url: LinearOAuthConfig.tokenURL, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formEncode(fields)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            var message = String(decoding: data.prefix(300), as: UTF8.self)
            if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                message = (object["error_description"] as? String) ?? (object["error"] as? String) ?? message
            }
            throw LinearError.oauth("Token alınamadı (\(status)): \(message)")
        }
        do {
            return try JSONDecoder().decode(LinearTokenResponse.self, from: data)
        } catch {
            throw LinearError.oauth("Linear token yanıtı okunamadı.")
        }
    }
}

/// One-shot HTTP listener that waits for the OAuth redirect on localhost.
final class OAuthLoopbackServer: @unchecked Sendable {
    private let port: UInt16
    private let path: String
    private let queue = DispatchQueue(label: "com.qullaq.oauth-loopback")
    private var listener: NWListener?
    private var continuation: CheckedContinuation<[String: String], Error>?
    private var finished = false

    init(port: UInt16 = LinearOAuthConfig.port, path: String = LinearOAuthConfig.callbackPath) {
        self.port = port
        self.path = path
    }

    /// Starts listening, calls `onReady` once the port is bound, and returns the
    /// callback's query parameters.
    func waitForCallback(timeout: TimeInterval, onReady: @escaping @Sendable () -> Void) async throws -> [String: String] {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[String: String], Error>) in
                queue.async {
                    self.continuation = continuation
                    do {
                        let parameters = NWParameters.tcp
                        parameters.acceptLocalOnly = true
                        parameters.allowLocalEndpointReuse = true
                        guard let nwPort = NWEndpoint.Port(rawValue: self.port) else {
                            self.finish(.failure(LinearError.oauth("Geçersiz port.")))
                            return
                        }
                        let listener = try NWListener(using: parameters, on: nwPort)
                        self.listener = listener
                        listener.stateUpdateHandler = { [weak self] state in
                            switch state {
                            case .ready:
                                onReady()
                            case .failed(let error):
                                self?.finish(.failure(LinearError.oauth("Yerel bağlantı noktası \(self?.port ?? 0) açılamadı: \(error.localizedDescription)")))
                            default:
                                break
                            }
                        }
                        listener.newConnectionHandler = { [weak self] connection in
                            self?.handle(connection)
                        }
                        listener.start(queue: self.queue)
                        self.queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
                            self?.finish(.failure(LinearError.oauth("Linear girişi 3 dakika içinde tamamlanmadı.")))
                        }
                    } catch {
                        self.finish(.failure(LinearError.oauth("Yerel dinleyici başlatılamadı: \(error.localizedDescription)")))
                    }
                }
            }
        } onCancel: {
            self.queue.async { self.finish(.failure(CancellationError())) }
        }
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, _, _ in
            guard let self else { return }
            let request = data.map { String(decoding: $0, as: UTF8.self) } ?? ""
            let target = Self.requestTarget(from: request)
            guard let target, let components = URLComponents(string: "http://localhost\(target)"), components.path == self.path else {
                self.respond(connection, status: "404 Not Found", html: "")
                return
            }
            var params: [String: String] = [:]
            for item in components.queryItems ?? [] {
                params[item.name] = item.value ?? ""
            }
            let success = params["code"] != nil && params["error"] == nil
            self.respond(connection, status: "200 OK", html: Self.page(success: success))
            self.finish(.success(params))
        }
    }

    static func requestTarget(from request: String) -> String? {
        guard let line = request.split(separator: "\r\n", maxSplits: 1).first ?? request.split(separator: "\n").first else { return nil }
        let parts = line.split(separator: " ")
        guard parts.count >= 2, parts[0] == "GET" else { return nil }
        return String(parts[1])
    }

    private func respond(_ connection: NWConnection, status: String, html: String) {
        let body = Data(html.utf8)
        let header = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(header.utf8) + body, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func finish(_ result: Result<[String: String], Error>) {
        guard !finished else { return }
        finished = true
        listener?.cancel()
        listener = nil
        let continuation = self.continuation
        self.continuation = nil
        continuation?.resume(with: result)
    }

    static func page(success: Bool) -> String {
        let title = success ? "Qullaq bağlandı" : "Bağlantı tamamlanmadı"
        let message = success
            ? "Linear hesabın Qullaq'a bağlandı. Bu sekmeyi kapatabilirsin."
            : "Linear izni verilmedi ya da bir hata oluştu. Qullaq'a dönüp tekrar deneyebilirsin."
        return """
        <!doctype html>
        <html lang="tr"><head><meta charset="utf-8"><title>\(title)</title>
        <style>
        html,body{height:100%;margin:0}
        body{display:flex;align-items:center;justify-content:center;background:radial-gradient(circle at 50% 0%,#3a0066 0%,#12001e 55%,#000 100%);
        font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text",sans-serif;color:#fff}
        .card{text-align:center;padding:48px 56px;border-radius:28px;background:rgba(255,255,255,.04);border:1px solid rgba(162,28,255,.45);
        box-shadow:0 0 80px rgba(162,28,255,.35)}
        .dot{width:56px;height:56px;margin:0 auto 20px;border-radius:50%;background:linear-gradient(135deg,#cb4dff,#a21cff,#6400f0);
        box-shadow:0 0 40px #a21cff}
        h1{margin:0 0 8px;font-size:24px;letter-spacing:-.01em}
        p{margin:0;color:rgba(255,255,255,.65);font-size:15px}
        </style></head>
        <body><div class="card"><div class="dot"></div><h1>\(title)</h1><p>\(message)</p></div></body></html>
        """
    }
}
