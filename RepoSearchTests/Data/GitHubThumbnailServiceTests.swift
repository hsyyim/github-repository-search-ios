//
//  GitHubThumbnailServiceTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
import Testing
@testable import RepoSearch

/// `URLProtocol` 스텁으로 요청 주소와 에러 구분을 확인한다. 실제 서버를 부르지 않는다.
@Suite("썸네일 Service (GitHub)", .serialized)
struct GitHubThumbnailServiceTests {
    /// 스텁의 상태를 다른 스위트와 나누는 기준. 이 스위트의 요청은 모두 이 호스트로 보낸다.
    private static let host = "avatars.githubusercontent.com"

    private let avatarURL = URL(string: "https://avatars.githubusercontent.com/u/10639145?v=4")!

    init() {
        StubURLProtocol.reset(host: Self.host)
    }

    private func makeService() -> GitHubThumbnailService {
        GitHubThumbnailService(session: StubURLProtocol.makeSession())
    }

    @Test("크기 파라미터를 붙인다. 다른 쿼리는 그대로 두고 이미 있는 크기는 바꾼다", arguments: [
        ("https://avatars.githubusercontent.com/u/1?v=4", "https://avatars.githubusercontent.com/u/1?v=4&s=120"),
        ("https://avatars.githubusercontent.com/u/1", "https://avatars.githubusercontent.com/u/1?s=120"),
        ("https://avatars.githubusercontent.com/u/1?s=460&v=4", "https://avatars.githubusercontent.com/u/1?v=4&s=120"),
    ])
    func addsSizeParameter(original: String, expected: String) async throws {
        StubURLProtocol.setStub(.response(status: 200), host: Self.host)

        _ = try await makeService().data(for: try #require(URL(string: original)))

        let requests = StubURLProtocol.requests(host: Self.host)
        #expect(requests.count == 1)
        #expect(requests.first?.url?.absoluteString == expected)
    }

    @Test("요청 제한 시간은 10초다")
    func setsTimeout() async throws {
        StubURLProtocol.setStub(.response(status: 200), host: Self.host)

        _ = try await makeService().data(for: avatarURL)

        let request = try #require(StubURLProtocol.requests(host: Self.host).first)
        #expect(request.timeoutInterval == 10)
    }

    @Test("응답 본문을 그대로 돌려준다")
    func returnsBody() async throws {
        let body = Data([0x89, 0x50, 0x4E, 0x47])
        StubURLProtocol.setStub(.response(status: 200, body: body), host: Self.host)

        let data = try await makeService().data(for: avatarURL)

        #expect(data == body)
    }

    @Test("200번대가 아닌 응답은 badResponse다", arguments: [304, 403, 404, 429, 500])
    func mapsFailureStatus(status: Int) async {
        StubURLProtocol.setStub(.response(status: status, body: Data("error".utf8)), host: Self.host)

        await #expect(throws: ThumbnailError.badResponse) {
            try await makeService().data(for: avatarURL)
        }
    }

    @Test("서버에 닿지 못하면 network다", arguments: [
        URLError.Code.notConnectedToInternet, .timedOut, .cannotFindHost,
    ])
    func mapsNetworkFailure(code: URLError.Code) async {
        StubURLProtocol.setStub(.failure(code), host: Self.host)

        await #expect(throws: ThumbnailError.network) {
            try await makeService().data(for: avatarURL)
        }
    }

    @Test("세션이 취소를 알리면 CancellationError로 올린다")
    func mapsCancelledURLError() async {
        StubURLProtocol.setStub(.failure(.cancelled), host: Self.host)

        await #expect(throws: CancellationError.self) {
            try await makeService().data(for: avatarURL)
        }
    }

    @Test("작업을 취소하면 CancellationError로 끝난다")
    func cancelledTaskThrowsCancellation() async {
        StubURLProtocol.setStub(.response(status: 200), host: Self.host)
        let service = makeService()
        let url = avatarURL

        let task = Task {
            // 요청을 시작하기 전에 취소가 반영되도록 기다린다.
            while !Task.isCancelled { await Task.yield() }
            return try await service.data(for: url)
        }
        task.cancel()

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
    }
}
