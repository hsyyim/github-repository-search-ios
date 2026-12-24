//
//  StubRepositorySearchServiceTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
import Testing
@testable import RepoSearch

@Suite("스텁 검색 Service")
struct StubRepositorySearchServiceTests {
    private let keyword = SearchKeyword("swift")!

    @Test("전체 건수를 페이지 크기로 나눠 준다", arguments: [
        (1, [1, 2, 3, 4, 5]),
        (2, [6, 7, 8, 9, 10]),
        (3, [11, 12]),
        (4, []),
    ])
    func pages(page: Int, expectedIDs: [Int]) async throws {
        let service = StubRepositorySearchService(scenario: StubSearchScenario(total: 12, pageSize: 5))

        let result = try await service.search(keyword, page: page)

        #expect(result.totalCount == 12)
        #expect(result.repositories.map(\.id) == expectedIDs)
    }

    @Test("전체 수 증가를 주면 페이지마다 전체 수가 그만큼 늘고, 저장소는 그대로다", arguments: [
        (1, 12), (2, 13), (3, 14),
    ])
    func totalStep(page: Int, expectedTotal: Int) async throws {
        let service = StubRepositorySearchService(
            scenario: StubSearchScenario(total: 12, pageSize: 5, totalStep: 1)
        )

        let result = try await service.search(keyword, page: page)

        #expect(result.totalCount == expectedTotal)
        #expect(result.repositories.count == [5, 5, 2][page - 1])
    }

    @Test("저장소 이름에 검색어와 번호가 들어간다")
    func names() async throws {
        let service = StubRepositorySearchService(scenario: StubSearchScenario(total: 2, pageSize: 5))

        let result = try await service.search(keyword, page: 1)

        #expect(result.repositories.map(\.name) == ["swift-1", "swift-2"])
        #expect(result.repositories.map(\.ownerLogin) == ["owner1", "owner2"])
    }

    @Test("전체 건수가 0이면 빈 페이지다")
    func empty() async throws {
        let service = StubRepositorySearchService(scenario: StubSearchScenario(total: 0))

        let result = try await service.search(keyword, page: 1)

        #expect(result == RepositorySearchPage(totalCount: 0, repositories: []))
    }

    @Test("1,000건 뒤에서 시작하는 페이지는 거절한다")
    func rejectsBeyondLimit() async throws {
        let service = StubRepositorySearchService(scenario: StubSearchScenario(total: 5_000, pageSize: 30))

        let last = try await service.search(keyword, page: 34)
        #expect(last.repositories.count == 30)
        await #expect(throws: RepositorySearchError.requestRejected) {
            try await service.search(keyword, page: 35)
        }
    }

    @Test("지정한 페이지만 네트워크 에러로 실패한다")
    func networkFailure() async throws {
        let service = StubRepositorySearchService(
            scenario: StubSearchScenario(total: 12, pageSize: 5, failPage: 2, failure: .network)
        )

        let first = try await service.search(keyword, page: 1)
        #expect(first.repositories.count == 5)
        await #expect(throws: RepositorySearchError.network) {
            try await service.search(keyword, page: 2)
        }
    }

    @Test("요청 한도 초과는 60초 뒤에 풀린다고 답한다")
    func rateLimited() async {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let service = StubRepositorySearchService(
            scenario: StubSearchScenario(failPage: 1, failure: .rateLimited),
            now: { now }
        )

        await #expect(throws: RepositorySearchError.rateLimited(retryAt: now.addingTimeInterval(60))) {
            try await service.search(keyword, page: 1)
        }
    }

    @Test("멈춤은 취소될 때까지 답하지 않고, 취소되면 CancellationError로 끝난다")
    func hang() async {
        let service = StubRepositorySearchService(
            scenario: StubSearchScenario(failPage: 1, failure: .hang)
        )
        let keyword = keyword
        let task = Task { try await service.search(keyword, page: 1) }

        try? await Task.sleep(for: .milliseconds(50))
        task.cancel()

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
    }

    @Test("지연을 주면 그만큼 기다린 뒤에 답한다")
    func delay() async throws {
        let service = StubRepositorySearchService(scenario: StubSearchScenario(total: 3, delay: 0.1))
        let clock = ContinuousClock()

        let started = clock.now
        let result = try await service.search(keyword, page: 1)

        #expect(result.repositories.count == 3)
        #expect(clock.now - started >= .milliseconds(100))
    }

    @Test("썸네일 스텁은 이미지로 읽히는 바이트를 준다")
    func thumbnail() async throws {
        let data = try await StubThumbnailService().data(for: URL(string: "https://stub.invalid/avatar/3")!)

        #expect(data.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    }
}
