//
//  StubURLProtocol.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation
import os

/// 네트워크 대신 정해 둔 응답을 돌려준다. 받은 요청은 기록한다.
///
/// 상태는 요청 주소의 호스트별로 나뉜다. 스위트끼리는 병렬로 돌기 때문에 스위트마다 다른 호스트를 쓴다.
/// 한 스위트 안에서는 상태가 하나이므로 `.serialized`로 돌리고, 테스트를 시작할 때 `reset(host:)`을 부른다.
final class StubURLProtocol: URLProtocol {
    enum Stub: Sendable {
        case response(status: Int, headers: [String: String] = [:], body: Data = Data())
        case failure(URLError.Code)
    }

    private struct State {
        var stub: Stub?
        var requests: [URLRequest] = []
    }

    private static let states = OSAllocatedUnfairLock(initialState: [String: State]())

    static func requests(host: String) -> [URLRequest] {
        states.withLock { $0[host]?.requests ?? [] }
    }

    static func reset(host: String) {
        states.withLock { $0[host] = nil }
    }

    static func setStub(_ stub: Stub, host: String) {
        states.withLock { $0[host, default: State()].stub = stub }
    }

    /// 이 스텁만 거치는 세션. 디스크 캐시와 쿠키를 쓰지 않는다.
    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let request = self.request
        let host = request.url?.host() ?? ""
        let stub = Self.states.withLock { states -> Stub? in
            states[host, default: State()].requests.append(request)
            return states[host]?.stub
        }

        switch stub {
        case let .response(status, headers, body):
            guard let url = request.url,
                  let response = HTTPURLResponse(
                      url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers
                  )
            else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        case let .failure(code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case nil:
            // 스텁을 정하지 않은 요청은 실패시킨다. 실제 네트워크로 나가지 않는다.
            client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
        }
    }

    override func stopLoading() {}
}
