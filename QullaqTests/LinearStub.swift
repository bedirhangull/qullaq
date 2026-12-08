//
//  LinearStub.swift
//  QullaqTests
//
//  URLProtocol stub: Linear tests never reach api.linear.app, so nothing is ever written to a
//  real workspace.
//

import Foundation
@testable import Qullaq

final class LinearStub: URLProtocol {
    struct Recorded {
        var query: String
        var variables: [String: Any]
        var authorization: String?
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: ((Recorded) -> [String: Any])?
    nonisolated(unsafe) private static var recorded: [Recorded] = []

    /// `handler` returns the JSON body (`["data": …]` or `["errors": …]`).
    static func install(_ handler: @escaping (Recorded) -> [String: Any]) {
        lock.lock(); defer { lock.unlock() }
        self.handler = handler
        recorded = []
    }

    static var requests: [Recorded] {
        lock.lock(); defer { lock.unlock() }
        return recorded
    }

    static func client() -> LinearGraphQLClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LinearStub.self]
        return LinearGraphQLClient(authorization: "lin_api_test", session: URLSession(configuration: configuration))
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var bodyData = request.httpBody
        if bodyData == nil, let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let read = stream.read(&buffer, maxLength: buffer.count)
                if read <= 0 { break }
                data.append(buffer, count: read)
            }
            stream.close()
            bodyData = data
        }
        let body = bodyData.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        let entry = Recorded(
            query: body["query"] as? String ?? "",
            variables: body["variables"] as? [String: Any] ?? [:],
            authorization: request.value(forHTTPHeaderField: "Authorization")
        )
        Self.lock.lock()
        Self.recorded.append(entry)
        let handler = Self.handler
        Self.lock.unlock()

        let reply = handler?(entry) ?? ["errors": [["message": "no stub"]]]
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: (try? JSONSerialization.data(withJSONObject: reply)) ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

enum LinearFixtures {
    static let teamDirectory: [String: Any] = [
        "data": [
            "team": [
                "id": "team-1",
                "members": ["nodes": [
                    ["id": "u-me", "name": "Yiğit Önay", "displayName": "yigit", "email": "yigit@example.com", "active": true],
                    ["id": "u-sara", "name": "Sara Yılmaz", "displayName": "sara", "email": "sara@example.com", "active": true],
                    ["id": "u-old", "name": "Eski Üye", "displayName": "eski", "email": "eski@example.com", "active": false],
                ]],
            ],
            "issueLabels": ["nodes": [
                ["id": "l-bug", "name": "bug"],
                ["id": "l-feature", "name": "Feature"],
                ["id": "l-research", "name": "Araştırma"],
            ]],
        ],
    ]

    static func created(_ identifier: String) -> [String: Any] {
        ["data": ["issueCreate": ["success": true, "issue": ["id": "id-\(identifier)", "identifier": identifier, "url": "https://linear.app/t/issue/\(identifier)"]]]]
    }

    static func comment(_ id: String) -> [String: Any] {
        ["data": ["commentCreate": ["success": true, "comment": ["id": id, "url": "https://linear.app/t/comment/\(id)"]]]]
    }

    static func issue(_ identifier: String) -> [String: Any] {
        ["data": ["issue": ["id": "id-\(identifier)", "identifier": identifier, "url": "https://linear.app/t/issue/\(identifier)"]]]
    }
}
