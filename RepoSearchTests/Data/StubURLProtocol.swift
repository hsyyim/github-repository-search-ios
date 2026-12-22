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
/// 상태가 타입에 하나뿐이라 이 스텁을 쓰는 스위트는 `.serialized`로 돌리고,
/// 테스트를 시작할 때 `reset()`을 부른다.
final class StubURLProtocol: URLProtocol {
    enum Stub: Sendable {
        case response(status: Int, headers: [String: String] = [:], body: Data = Data())
        case failure(URLError.Code)
    }

    private struct State {
        var stub: Stub?
        var requests: [URLRequest] = []
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    static var requests: [URLRequest] {
        state.withLock { $0.requests }
    }

    static func reset() {
        state.withLock { $0 = State() }
    }

    static func setStub(_ stub: Stub) {
        state.withLock { $0.stub = stub }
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
        let stub = Self.state.withLock { state -> Stub? in
            state.requests.append(request)
            return state.stub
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
