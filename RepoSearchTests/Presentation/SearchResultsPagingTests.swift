//
//  SearchResultsPagingTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
import Testing
@testable import RepoSearch

@MainActor
// 요청을 기다리는 도우미에는 제한 시간이 없다. 회귀가 나면 멈추지 않고 실패하게 한다.
@Suite("검색 결과 ViewModel: 페이징", .timeLimit(.minutes(1)))
struct SearchResultsPagingTests {
    private let service = ControlledSearchService()
    private let swift = SearchKeyword("swift")!
    private let kotlin = SearchKeyword("kotlin")!

    /// 첫 페이지까지 불러온 ViewModel. 요청 0번이 첫 페이지다.
    private func loadedViewModel(first: RepositorySearchPage) async -> SearchResultsViewModel {
        let viewModel = SearchResultsViewModel(service: service)
        let task = viewModel.search(swift)
        await service.waitForRequests(1)
        await service.respond(to: 0, with: .success(first))
        await task.value
        return viewModel
    }

    /// 기준 행을 나타나게 해서 다음 페이지를 요청하고, `index`번째 요청에 답한 뒤 끝날 때까지 기다린다.
    private func loadNext(
        _ viewModel: SearchResultsViewModel,
        rowID: Int,
        request index: Int,
        with result: Result<RepositorySearchPage, any Error>
    ) async throws {
        let task = try #require(viewModel.rowAppeared(rowID))
        await service.waitForRequests(index + 1)
        await service.respond(to: index, with: result)
        await task.value
    }

    private func ids(_ viewModel: SearchResultsViewModel) -> [Int] {
        guard case .loaded(_, let repositories, _) = viewModel.state else { return [] }
        return repositories.map(\.id)
    }

    private func nextPage(_ viewModel: SearchResultsViewModel) -> SearchResultsViewModel.NextPage? {
        guard case .loaded(_, _, let nextPage) = viewModel.state else { return nil }
        return nextPage
    }

    // MARK: 요청 시점

    @Test("첫 페이지의 절반 지점 행이 나타나야 다음 페이지를 요청한다")
    func requestsAtHalfway() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))

        #expect(viewModel.rowAppeared(0) == nil)
        #expect(viewModel.rowAppeared(14) == nil)
        #expect(viewModel.rowAppeared(16) == nil)
        #expect(await service.requests.count == 1)

        let task = try #require(viewModel.rowAppeared(15))
        #expect(nextPage(viewModel) == .loading)
        await service.waitForRequests(2)
        #expect(await service.requests.last == .init(keyword: swift, page: 2))

        await service.respond(to: 1, with: .success(.sample(count: 30, totalCount: 100, firstID: 30)))
        await task.value
    }

    @Test("다음 페이지를 이어 붙이고, 기준 행은 붙인 페이지의 절반 지점으로 옮겨진다")
    func appendsAndMovesThreshold() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))

        try await loadNext(
            viewModel, rowID: 15, request: 1,
            with: .success(.sample(count: 30, totalCount: 100, firstID: 30))
        )

        #expect(ids(viewModel) == Array(0..<60))
        #expect(nextPage(viewModel) == .idle)
        #expect(viewModel.rowAppeared(15) == nil)
        #expect(viewModel.rowAppeared(44) == nil)

        let task = try #require(viewModel.rowAppeared(45))
        await service.waitForRequests(3)
        #expect(await service.requests.last == .init(keyword: swift, page: 3))
        await service.respond(to: 2, with: .success(.sample(count: 30, totalCount: 100, firstID: 60)))
        await task.value
        #expect(ids(viewModel) == Array(0..<90))
    }

    @Test("불러오는 중에는 기준 행이 다시 나타나도 한 번만 요청한다")
    func noDuplicateRequests() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))

        let task = try #require(viewModel.rowAppeared(15))
        #expect(viewModel.rowAppeared(15) == nil)
        #expect(viewModel.retryNextPage() == nil)
        await service.waitForRequests(2)
        await service.respond(to: 1, with: .success(.sample(count: 30, totalCount: 100, firstID: 30)))
        await task.value

        #expect(await service.requests.count == 2)
    }

    @Test("한 건뿐인 페이지는 그 행이 기준이다")
    func singleRowPage() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 1, totalCount: 3))

        #expect(viewModel.rowAppeared(0) != nil)
    }

    // MARK: 종료 조건

    @Test("받은 건수가 전체 수에 닿으면 끝이다")
    func finishesAtTotalCount() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 45))
        #expect(nextPage(viewModel) == .idle)

        try await loadNext(
            viewModel, rowID: 15, request: 1,
            with: .success(.sample(count: 15, totalCount: 45, firstID: 30))
        )

        #expect(ids(viewModel).count == 45)
        #expect(nextPage(viewModel) == .finished)
        #expect(viewModel.rowAppeared(37) == nil)
        #expect(await service.requests.count == 2)
    }

    @Test("첫 페이지가 전부면 처음부터 끝이다")
    func finishedOnFirstPage() async {
        let viewModel = await loadedViewModel(first: .sample(count: 12, totalCount: 12))

        #expect(nextPage(viewModel) == .finished)
        #expect(viewModel.rowAppeared(6) == nil)
    }

    @Test("전체 수가 훨씬 커도 받은 건수가 1,000건에 닿으면 끝이다")
    func finishesAtAvailableLimit() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 500, totalCount: 459_729))
        #expect(nextPage(viewModel) == .idle)

        try await loadNext(
            viewModel, rowID: 250, request: 1,
            with: .success(.sample(count: 500, totalCount: 459_729, firstID: 500))
        )

        #expect(ids(viewModel).count == 1_000)
        #expect(nextPage(viewModel) == .finished)
    }

    @Test("1,000건에 걸친 페이지는 통째로 받고, 그 뒤는 요청하지 않는다")
    func crossesAvailableLimitOnce() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 400, totalCount: 5_000))
        try await loadNext(
            viewModel, rowID: 200, request: 1,
            with: .success(.sample(count: 400, totalCount: 5_000, firstID: 400))
        )
        #expect(nextPage(viewModel) == .idle)

        try await loadNext(
            viewModel, rowID: 600, request: 2,
            with: .success(.sample(count: 400, totalCount: 5_000, firstID: 800))
        )

        #expect(ids(viewModel).count == 1_200)
        #expect(nextPage(viewModel) == .finished)
        #expect(viewModel.rowAppeared(1_000) == nil)
        #expect(await service.requests.count == 3)
    }

    @Test("빈 페이지가 오면 끝이다")
    func finishesOnEmptyPage() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))

        try await loadNext(
            viewModel, rowID: 15, request: 1,
            with: .success(.sample(count: 0, totalCount: 100))
        )

        #expect(ids(viewModel) == Array(0..<30))
        #expect(nextPage(viewModel) == .finished)
    }

    @Test("다음 페이지의 요청이 거절되면 에러가 아니라 끝이다")
    func rejectedNextPageFinishes() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))

        try await loadNext(
            viewModel, rowID: 15, request: 1,
            with: .failure(RepositorySearchError.requestRejected)
        )

        #expect(ids(viewModel) == Array(0..<30))
        #expect(nextPage(viewModel) == .finished)
        #expect(viewModel.retryNextPage() == nil)
    }

    // MARK: 실패와 다시 시도

    @Test("다음 페이지가 실패해도 불러온 목록은 남는다", arguments: [
        RepositorySearchError.network,
        .rateLimited(retryAt: Date(timeIntervalSince1970: 1_800_000_000)),
        .server(statusCode: 500),
        .invalidResponse,
    ])
    func nextPageFailureKeepsList(error: RepositorySearchError) async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))

        try await loadNext(viewModel, rowID: 15, request: 1, with: .failure(error))

        #expect(ids(viewModel) == Array(0..<30))
        #expect(nextPage(viewModel) == .failed(error))
    }

    @Test("약속하지 않은 에러가 와도 다음 페이지가 로딩에 머물지 않는다")
    func unknownNextPageError() async throws {
        struct Unknown: Error {}
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))

        try await loadNext(viewModel, rowID: 15, request: 1, with: .failure(Unknown()))

        #expect(nextPage(viewModel) == .failed(.invalidResponse))
    }

    @Test("실패한 뒤에는 행이 나타나도 요청하지 않고, 다시 시도해야 같은 페이지를 요청한다")
    func retryNextPage() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))
        try await loadNext(
            viewModel, rowID: 15, request: 1,
            with: .failure(RepositorySearchError.network)
        )

        #expect(viewModel.rowAppeared(15) == nil)
        #expect(await service.requests.count == 2)

        let task = try #require(viewModel.retryNextPage())
        #expect(nextPage(viewModel) == .loading)
        await service.waitForRequests(3)
        #expect(await service.requests.last == .init(keyword: swift, page: 2))
        await service.respond(to: 2, with: .success(.sample(count: 30, totalCount: 100, firstID: 30)))
        await task.value

        #expect(ids(viewModel) == Array(0..<60))
        #expect(nextPage(viewModel) == .idle)
    }

    @Test("다음 페이지가 실패 상태가 아니면 다시 시도는 아무것도 하지 않는다")
    func retryNextPageOnlyAfterFailure() async {
        let idle = SearchResultsViewModel(service: service)
        #expect(idle.retryNextPage() == nil)

        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))
        #expect(viewModel.retryNextPage() == nil)
        #expect(await service.requests.count == 1)
    }

    @Test("다음 페이지의 실패는 첫 페이지의 다시 시도와 무관하다")
    func firstPageRetryIgnoresNextPageFailure() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))
        try await loadNext(
            viewModel, rowID: 15, request: 1,
            with: .failure(RepositorySearchError.network)
        )

        #expect(viewModel.retry() == nil)
        #expect(ids(viewModel) == Array(0..<30))
    }

    // MARK: 겹친 저장소와 건수

    @Test("이미 있는 저장소는 빼고 붙이고, 기준 행은 붙인 항목의 절반 지점이다")
    func removesDuplicates() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))

        // 25 ~ 54번이 온다. 25 ~ 29번은 이미 있다.
        try await loadNext(
            viewModel, rowID: 15, request: 1,
            with: .success(.sample(count: 30, totalCount: 100, firstID: 25))
        )

        #expect(ids(viewModel) == Array(0..<55))
        #expect(nextPage(viewModel) == .idle)
        // 붙인 25건(30 ~ 54번)의 절반 지점은 42번이다.
        #expect(viewModel.rowAppeared(40) == nil)
        #expect(viewModel.rowAppeared(42) != nil)
    }

    @Test("끝인지는 목록의 건수가 아니라 받은 건수로 판단한다")
    func finishesByReceivedCount() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 60))

        // 30건을 받았지만 5건이 겹쳐 목록은 55건이다. 받은 건수는 60건이라 끝이다.
        try await loadNext(
            viewModel, rowID: 15, request: 1,
            with: .success(.sample(count: 30, totalCount: 60, firstID: 25))
        )

        #expect(ids(viewModel).count == 55)
        #expect(nextPage(viewModel) == .finished)
        #expect(await service.requests.count == 2)
    }

    @Test("받은 페이지가 모두 이미 있는 저장소면 바로 다음 페이지를 요청한다")
    func skipsFullyDuplicatedPage() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))

        let task = try #require(viewModel.rowAppeared(15))
        await service.waitForRequests(2)
        await service.respond(to: 1, with: .success(.sample(count: 30, totalCount: 100)))
        await service.waitForRequests(3)

        #expect(await service.requests.last == .init(keyword: swift, page: 3))
        #expect(nextPage(viewModel) == .loading)
        #expect(ids(viewModel) == Array(0..<30))

        await service.respond(to: 2, with: .success(.sample(count: 30, totalCount: 100, firstID: 30)))
        await task.value

        #expect(ids(viewModel) == Array(0..<60))
        #expect(nextPage(viewModel) == .idle)
    }

    @Test("모두 겹친 페이지로 받은 건수가 전체 수에 닿으면 더 요청하지 않는다")
    func fullyDuplicatedLastPageFinishes() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 60))

        try await loadNext(
            viewModel, rowID: 15, request: 1,
            with: .success(.sample(count: 30, totalCount: 60))
        )

        #expect(ids(viewModel) == Array(0..<30))
        #expect(nextPage(viewModel) == .finished)
        #expect(await service.requests.count == 2)
    }

    @Test("모두 겹친 페이지 뒤에 실패하면, 다시 시도는 실패한 페이지부터다")
    func retryAfterSkippedPage() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))

        let task = try #require(viewModel.rowAppeared(15))
        await service.waitForRequests(2)
        await service.respond(to: 1, with: .success(.sample(count: 30, totalCount: 100)))
        await service.waitForRequests(3)
        await service.respond(to: 2, with: .failure(RepositorySearchError.network))
        await task.value
        #expect(nextPage(viewModel) == .failed(.network))

        let retry = try #require(viewModel.retryNextPage())
        await service.waitForRequests(4)
        #expect(await service.requests.last == .init(keyword: swift, page: 3))
        await service.respond(to: 3, with: .success(.sample(count: 30, totalCount: 100, firstID: 30)))
        await retry.value
        #expect(ids(viewModel) == Array(0..<60))
    }

    @Test("전체 수는 가장 최근 응답의 값이다")
    func latestTotalCount() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))
        let second = RepositorySearchPage.sample(count: 30, totalCount: 104, firstID: 30)

        try await loadNext(viewModel, rowID: 15, request: 1, with: .success(second))

        guard case .loaded(let totalCount, _, _) = viewModel.state else {
            Issue.record("목록 상태가 아니다")
            return
        }
        #expect(totalCount == 104)
    }

    // MARK: 새 검색과 그만두기

    @Test("다음 페이지를 불러오는 중에 새로 검색하면 늦게 온 응답을 버린다")
    func newSearchDropsLateNextPage() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))
        let nextTask = try #require(viewModel.rowAppeared(15))
        await service.waitForRequests(2)

        let searchTask = viewModel.search(kotlin)
        #expect(nextTask.isCancelled)
        await service.waitForRequests(3)
        await service.respond(to: 1, with: .success(.sample(count: 30, totalCount: 100, firstID: 30)))
        await nextTask.value
        #expect(viewModel.state == .loading)

        let new = RepositorySearchPage.sample(count: 4, totalCount: 4, prefix: "kotlin", firstID: 500)
        await service.respond(to: 2, with: .success(new))
        await searchTask.value

        #expect(viewModel.state == .loaded(totalCount: 4, repositories: new.repositories, nextPage: .finished))
    }

    @Test("새로 검색하면 페이지와 기준 행이 처음부터다")
    func newSearchResetsPaging() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))
        try await loadNext(
            viewModel, rowID: 15, request: 1,
            with: .success(.sample(count: 30, totalCount: 100, firstID: 30))
        )

        let searchTask = viewModel.search(kotlin)
        await service.waitForRequests(3)
        // 이전 검색과 같은 식별자가 와도 새 목록에서는 겹친 것이 아니다.
        await service.respond(to: 2, with: .success(.sample(count: 30, totalCount: 100)))
        await searchTask.value

        #expect(ids(viewModel) == Array(0..<30))
        #expect(viewModel.rowAppeared(45) == nil)
        let task = try #require(viewModel.rowAppeared(15))
        await service.waitForRequests(4)
        #expect(await service.requests.last == .init(keyword: kotlin, page: 2))
        await service.respond(to: 3, with: .success(.sample(count: 0, totalCount: 100)))
        await task.value
    }

    @Test("다음 페이지를 불러오는 중에 그만두면 늦게 온 응답을 버린다")
    func cancelDropsLateNextPage() async throws {
        let viewModel = await loadedViewModel(first: .sample(count: 30, totalCount: 100))
        let task = try #require(viewModel.rowAppeared(15))
        await service.waitForRequests(2)

        viewModel.cancel()
        #expect(task.isCancelled)
        await service.respond(to: 1, with: .success(.sample(count: 30, totalCount: 100, firstID: 30)))
        await task.value

        #expect(viewModel.state == .idle)
        #expect(viewModel.rowAppeared(15) == nil)
    }
}
