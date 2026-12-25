//
//  GitHubRepositorySearchServiceTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation
import Testing
@testable import RepoSearch

/// `URLProtocol` 스텁으로 요청 조립, 디코딩과 매핑, 에러 구분을 확인한다. 실제 API를 부르지 않는다.
@Suite("저장소 검색 Service (GitHub)", .serialized)
struct GitHubRepositorySearchServiceTests {
    /// 스텁의 상태를 다른 스위트와 나누는 기준. Service가 요청하는 호스트다.
    private static let host = "api.github.com"

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    init() {
        StubURLProtocol.reset(host: Self.host)
    }

    private func makeService() -> GitHubRepositorySearchService {
        let now = now
        return GitHubRepositorySearchService(session: StubURLProtocol.makeSession(), now: { now })
    }

    private func keyword(_ text: String) throws -> SearchKeyword {
        try #require(SearchKeyword(text))
    }

    private func stub(status: Int, headers: [String: String] = [:], json: String = "{}") {
        StubURLProtocol.setStub(.response(status: status, headers: headers, body: Data(json.utf8)), host: Self.host)
    }

    /// 실제 응답에서 쓰는 필드와 쓰지 않는 필드 일부만 남긴 것.
    private let twoItemsJSON = """
    {
      "total_count": 459068,
      "incomplete_results": false,
      "items": [
        {
          "id": 44838949,
          "node_id": "MDEwOlJlcG9zaXRvcnk0NDgzODk0OQ==",
          "name": "swift",
          "full_name": "apple/swift",
          "private": false,
          "owner": {
            "login": "apple",
            "id": 10639145,
            "avatar_url": "https://avatars.githubusercontent.com/u/10639145?v=4",
            "type": "Organization"
          },
          "html_url": "https://github.com/apple/swift",
          "description": "The Swift Programming Language",
          "stargazers_count": 60000,
          "language": "C++"
        },
        {
          "id": 790019,
          "name": "swift",
          "full_name": "openstack/swift",
          "owner": {
            "login": "openstack",
            "avatar_url": "https://avatars.githubusercontent.com/u/324574?v=4"
          },
          "html_url": "https://github.com/openstack/swift",
          "description": null
        }
      ]
    }
    """

    // MARK: 요청

    @Test("검색어, 페이지, 페이지 크기를 쿼리에 넣고 GitHub API 헤더를 붙인다")
    func buildsRequest() async throws {
        stub(status: 200, json: twoItemsJSON)

        _ = try await makeService().search(try keyword("swift"), page: 3)

        let request = try #require(StubURLProtocol.requests(host: Self.host).first)
        #expect(StubURLProtocol.requests(host: Self.host).count == 1)
        #expect(request.url?.absoluteString
            == "https://api.github.com/search/repositories?q=swift&page=3&per_page=30")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json")
        #expect(request.value(forHTTPHeaderField: "X-GitHub-Api-Version") == "2022-11-28")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test("제한 시간을 15초로 둔다. 다음 페이지 요청도 같다", arguments: [1, 2])
    func setsTimeout(page: Int) async throws {
        stub(status: 200, json: twoItemsJSON)

        _ = try await makeService().search(try keyword("swift"), page: page)

        let request = try #require(StubURLProtocol.requests(host: Self.host).first)
        #expect(request.timeoutInterval == 15)
    }

    @Test("검색어의 공백, 한글, 기호를 인코딩한다", arguments: [
        ("swift ui", "swift%20ui"),
        ("c++", "c%2B%2B"),
        ("한글", "%ED%95%9C%EA%B8%80"),
        ("a&b=c", "a%26b%3Dc"),
        ("user:apple", "user:apple"),
    ])
    func encodesKeyword(input: String, encoded: String) async throws {
        stub(status: 200, json: twoItemsJSON)

        _ = try await makeService().search(try keyword(input), page: 1)

        let url = try #require(StubURLProtocol.requests(host: Self.host).first?.url)
        #expect(url.absoluteString
            == "https://api.github.com/search/repositories?q=\(encoded)&page=1&per_page=30")
    }

    // MARK: 디코딩과 매핑

    @Test("응답을 Domain으로 옮긴다. 순서를 지키고 쓰지 않는 필드는 무시한다")
    func decodesAndMaps() async throws {
        stub(status: 200, json: twoItemsJSON)

        let page = try await makeService().search(try keyword("swift"), page: 1)

        #expect(page == RepositorySearchPage(
            totalCount: 459_068,
            repositories: [
                Repository(
                    id: 44_838_949,
                    name: "swift",
                    ownerLogin: "apple",
                    avatarURL: try #require(URL(string: "https://avatars.githubusercontent.com/u/10639145?v=4")),
                    htmlURL: try #require(URL(string: "https://github.com/apple/swift"))
                ),
                Repository(
                    id: 790_019,
                    name: "swift",
                    ownerLogin: "openstack",
                    avatarURL: try #require(URL(string: "https://avatars.githubusercontent.com/u/324574?v=4")),
                    htmlURL: try #require(URL(string: "https://github.com/openstack/swift"))
                ),
            ]
        ))
    }

    @Test("결과가 0건이면 빈 페이지다")
    func decodesEmptyResult() async throws {
        stub(status: 200, json: #"{"total_count": 0, "incomplete_results": false, "items": []}"#)

        let page = try await makeService().search(try keyword("zzzzqqqq"), page: 1)

        #expect(page == RepositorySearchPage(totalCount: 0, repositories: []))
    }

    @Test("읽을 수 없는 응답은 invalidResponse다", arguments: [
        "not json",
        "{}",
        #"{"total_count": 1}"#,
        // 항목 하나가 깨지면 응답 전체를 버린다.
        #"{"total_count": 1, "items": [{"id": 1, "name": "a", "html_url": "https://github.com/a/a"}]}"#,
        #"{"total_count": 1, "items": [{"id": 1, "name": "a", "html_url": "", "owner": {"login": "a", "avatar_url": "https://a.example/a.png"}}]}"#,
    ])
    func rejectsUnreadableBody(json: String) async throws {
        stub(status: 200, json: json)

        await #expect(throws: RepositorySearchError.invalidResponse) {
            try await makeService().search(try keyword("swift"), page: 1)
        }
    }

    // MARK: 에러

    @Test("429는 요청 한도 초과다. retry-after(초)를 시각으로 바꾼다")
    func mapsTooManyRequests() async throws {
        stub(status: 429, headers: ["Retry-After": "42"])

        await #expect(throws: RepositorySearchError.rateLimited(retryAt: now.addingTimeInterval(42))) {
            try await makeService().search(try keyword("swift"), page: 1)
        }
    }

    @Test("403에 남은 횟수가 0이면 요청 한도 초과다. 초기화 시각을 담는다")
    func mapsForbiddenWithExhaustedLimit() async throws {
        stub(status: 403, headers: [
            "X-RateLimit-Remaining": "0",
            "X-RateLimit-Reset": "1800000060",
        ])

        let expected = RepositorySearchError.rateLimited(retryAt: Date(timeIntervalSince1970: 1_800_000_060))
        await #expect(throws: expected) {
            try await makeService().search(try keyword("swift"), page: 1)
        }
    }

    @Test("retry-after와 초기화 시각이 둘 다 있으면 retry-after를 쓴다")
    func prefersRetryAfter() async throws {
        stub(status: 403, headers: [
            "Retry-After": "60",
            "X-RateLimit-Remaining": "5",
            "X-RateLimit-Reset": "1800009999",
        ])

        await #expect(throws: RepositorySearchError.rateLimited(retryAt: now.addingTimeInterval(60))) {
            try await makeService().search(try keyword("swift"), page: 1)
        }
    }

    @Test("한도 초과인데 시각을 알 수 없으면 시각 없이 올린다")
    func mapsRateLimitWithoutDate() async throws {
        stub(status: 429)

        await #expect(throws: RepositorySearchError.rateLimited(retryAt: nil)) {
            try await makeService().search(try keyword("swift"), page: 1)
        }
    }

    @Test("한도가 남아 있는 403은 요청 한도 초과가 아니다")
    func mapsForbiddenWithRemainingLimit() async throws {
        stub(status: 403, headers: ["X-RateLimit-Remaining": "7", "X-RateLimit-Reset": "1800000060"])

        await #expect(throws: RepositorySearchError.server(statusCode: 403)) {
            try await makeService().search(try keyword("swift"), page: 1)
        }
    }

    @Test("422는 본문과 관계없이 requestRejected다", arguments: [
        #"{"message": "Only the first 1000 search results are available", "status": "422"}"#,
        #"{"message": "Validation Failed", "errors": [{"field": "q", "code": "invalid"}], "status": "422"}"#,
    ])
    func mapsUnprocessable(json: String) async throws {
        stub(status: 422, json: json)

        await #expect(throws: RepositorySearchError.requestRejected) {
            try await makeService().search(try keyword("swift"), page: 35)
        }
    }

    @Test("그 밖의 실패 응답은 상태 코드를 담아 올린다", arguments: [304, 400, 404, 500, 503])
    func mapsOtherStatus(status: Int) async throws {
        stub(status: status)

        await #expect(throws: RepositorySearchError.server(statusCode: status)) {
            try await makeService().search(try keyword("swift"), page: 1)
        }
    }

    @Test("서버에 닿지 못하면 network다", arguments: [
        URLError.Code.notConnectedToInternet,
        .timedOut,
        .cannotFindHost,
        .networkConnectionLost,
    ])
    func mapsTransportFailure(code: URLError.Code) async throws {
        StubURLProtocol.setStub(.failure(code), host: Self.host)

        await #expect(throws: RepositorySearchError.network) {
            try await makeService().search(try keyword("swift"), page: 1)
        }
    }

    // MARK: 취소

    @Test("세션이 취소를 알리면 CancellationError로 올린다")
    func mapsCancelledURLError() async throws {
        StubURLProtocol.setStub(.failure(.cancelled), host: Self.host)

        await #expect(throws: CancellationError.self) {
            try await makeService().search(try keyword("swift"), page: 1)
        }
    }

    @Test("작업을 취소하면 CancellationError로 끝난다")
    func cancelledTaskThrowsCancellation() async throws {
        stub(status: 200, json: twoItemsJSON)
        let service = makeService()
        let keyword = try keyword("swift")

        let task = Task {
            // 요청을 시작하기 전에 취소가 반영되도록 기다린다.
            while !Task.isCancelled { await Task.yield() }
            return try await service.search(keyword, page: 1)
        }
        task.cancel()

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
    }
}
