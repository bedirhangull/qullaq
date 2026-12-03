//
//  AnthropicAPIClient.swift
//  Qullaq
//
//  Raw HTTP client for the Claude Messages API (there is no official Swift SDK).
//

import Foundation

enum AnthropicCredential: Sendable, Equatable {
    case apiKey(String)
    /// Short-lived OAuth token from `ant auth print-credentials --access-token`.
    case bearer(String)
}

enum AnthropicAPIClient {
    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let apiVersion = "2026-10-21"
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    static func makeRequest(
        credential: AnthropicCredential,
        model: String,
        effort: String,
        system: String,
        user: String,
        schema: [String: Any]
    ) throws -> URLRequest {
        var request = URLRequest(url: endpoint, timeoutInterval: 600)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")
        request.setValue(fallbackBeta, forHTTPHeaderField: "anthropic-beta")
        switch credential {
        case .apiKey(let key): request.setValue(key, forHTTPHeaderField: "x-api-key")
        case .bearer(let token): request.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
        }

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            "system": system,
            "messages": [["role": "user", "content": user]],
            "output_config": [
                "effort": effort,
                "format": ["type": "json_schema", "schema": schema],
            ],
            // Route safety-classifier refusals to Anthropic's recommended fallback model.
            "fallbacks": "default",
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return request
    }

    static func completeJSON(
        credential: AnthropicCredential,
        model: String,
        effort: String,
        system: String,
        user: String,
        schema: [String: Any]
    ) async throws -> Data {
        let request = try makeRequest(credential: credential, model: model, effort: effort, system: system, user: user, schema: schema)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where error.code == .timedOut {
            throw ClaudeError.timeout
        } catch {
            throw ClaudeError.network(error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw ClaudeError.http(status, errorMessage(from: data))
        }
        return try parseMessage(data)
    }

    /// Reads the structured JSON out of a Messages API response body.
    static func parseMessage(_ data: Data) throws -> Data {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ClaudeError.invalidResponse("JSON değil")
        }
        let stopReason = object["stop_reason"] as? String
        if stopReason == "refusal" {
            let details = object["stop_details"] as? [String: Any]
            throw ClaudeError.refusal(details?["category"] as? String)
        }
        if stopReason == "max_tokens" {
            throw ClaudeError.truncated
        }
        let blocks = object["content"] as? [[String: Any]] ?? []
        guard let text = blocks.first(where: { $0["type"] as? String == "text" })?["text"] as? String else {
            throw ClaudeError.invalidResponse("metin bloğu yok")
        }
        guard let json = JSONSchemaEncoding.extractJSONObject(from: text) else {
            throw ClaudeError.invalidResponse("yanıt şemaya uymuyor")
        }
        return json
    }

    static func errorMessage(from data: Data) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let error = object["error"] as? [String: Any],
           let message = error["message"] as? String {
            return message
        }
        return String(decoding: data.prefix(300), as: UTF8.self)
    }
}
