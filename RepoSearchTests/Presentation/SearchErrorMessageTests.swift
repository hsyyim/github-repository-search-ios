//
//  SearchErrorMessageTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
import Testing
@testable import RepoSearch

@Suite("검색 에러 문구")
struct SearchErrorMessageTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("에러 종류마다 문구가 정해져 있다", arguments: [
        (RepositorySearchError.network, "네트워크 연결을 확인해 주세요"),
        (.requestRejected, "검색어를 확인해 주세요"),
        (.server(statusCode: 500), "문제가 발생했습니다"),
        (.invalidResponse, "문제가 발생했습니다"),
        (.rateLimited(retryAt: nil), "요청이 많습니다. 잠시 후 다시 시도해 주세요"),
    ])
    func text(error: RepositorySearchError, expected: String) {
        #expect(SearchErrorMessage.text(for: error, now: now) == expected)
    }

    @Test("요청 한도 초과는 풀릴 때까지 남은 시간을 알려 준다", arguments: [
        (42.0, "요청이 많습니다. 42초 후에 다시 시도해 주세요"),
        (0.2, "요청이 많습니다. 1초 후에 다시 시도해 주세요"),
        (41.1, "요청이 많습니다. 42초 후에 다시 시도해 주세요"),
        (60.0, "요청이 많습니다. 60초 후에 다시 시도해 주세요"),
        (61.0, "요청이 많습니다. 2분 후에 다시 시도해 주세요"),
        (120.0, "요청이 많습니다. 2분 후에 다시 시도해 주세요"),
        (121.0, "요청이 많습니다. 3분 후에 다시 시도해 주세요"),
        (0.0, "요청이 많습니다. 다시 시도해 주세요"),
        (-30.0, "요청이 많습니다. 다시 시도해 주세요"),
    ])
    func rateLimited(remaining: TimeInterval, expected: String) {
        let error = RepositorySearchError.rateLimited(retryAt: now.addingTimeInterval(remaining))

        #expect(SearchErrorMessage.text(for: error, now: now) == expected)
    }

    @Test("검색어 문제만 다시 시도할 수 없다", arguments: [
        (RepositorySearchError.network, true),
        (.rateLimited(retryAt: nil), true),
        (.server(statusCode: 500), true),
        (.invalidResponse, true),
        (.requestRejected, false),
    ])
    func canRetry(error: RepositorySearchError, expected: Bool) {
        #expect(SearchErrorMessage.canRetry(error) == expected)
    }
}
