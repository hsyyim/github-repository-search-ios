//
//  SearchResultsViewModelTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
import Testing
@testable import RepoSearch

@MainActor
// 요청을 기다리는 도우미에는 제한 시간이 없다. 회귀가 나면 멈추지 않고 실패하게 한다.
@Suite("검색 결과 ViewModel", .timeLimit(.minutes(1)))
struct SearchResultsViewModelTests {
    private let service = ControlledSearchService()
    private let swift = SearchKeyword("swift")!
    private let kotlin = SearchKeyword("kotlin")!

    private func makeViewModel() -> SearchResultsViewModel {
        SearchResultsViewModel(service: service)
    }

    private func loaded(_ page: RepositorySearchPage) -> SearchResultsViewModel.State {
        .loaded(totalCount: page.totalCount, repositories: page.repositories, nextPage: .finished)
    }

    // MARK: 로딩, 성공, 0건

    @Test("처음에는 아무것도 요청하지 않는다")
    func startsIdle() async {
        let viewModel = makeViewModel()

        #expect(viewModel.state == .idle)
        #expect(await service.requests.isEmpty)
    }

    @Test("검색하면 로딩이고, 응답이 오면 전체 수와 목록을 보여 준다")
    func loadingThenLoaded() async {
        let viewModel = makeViewModel()
        let page = RepositorySearchPage.sample(count: 3, totalCount: 12_345)

        let task = viewModel.search(swift)
        #expect(viewModel.state == .loading)

        await service.waitForRequests(1)
        #expect(viewModel.state == .loading)
        await service.respond(to: 0, with: .success(page))
        await task.value

        #expect(viewModel.state == .loaded(totalCount: 12_345, repositories: page.repositories, nextPage: .idle))
        #expect(await service.requests == [.init(keyword: swift, page: 1)])
    }

    @Test("결과가 없으면 0건 상태다")
    func empty() async {
        let viewModel = makeViewModel()

        let task = viewModel.search(swift)
        await service.waitForRequests(1)
        await service.respond(to: 0, with: .success(.sample(count: 0)))
        await task.value

        #expect(viewModel.state == .empty)
    }

    // MARK: 에러와 재시도

    @Test("실패하면 에러 상태다", arguments: [
        RepositorySearchError.network,
        .rateLimited(retryAt: Date(timeIntervalSince1970: 1_800_000_000)),
        .rateLimited(retryAt: nil),
        .requestRejected,
        .server(statusCode: 500),
        .invalidResponse,
    ])
    func failed(error: RepositorySearchError) async {
        let viewModel = makeViewModel()

        let task = viewModel.search(swift)
        await service.waitForRequests(1)
        await service.respond(to: 0, with: .failure(error))
        await task.value

        #expect(viewModel.state == .failed(error))
    }

    @Test("약속하지 않은 에러가 와도 로딩에 머물지 않는다")
    func unknownErrorFails() async {
        struct Unknown: Error {}
        let viewModel = makeViewModel()

        let task = viewModel.search(swift)
        await service.waitForRequests(1)
        await service.respond(to: 0, with: .failure(Unknown()))
        await task.value

        #expect(viewModel.state == .failed(.invalidResponse))
    }

    @Test("다시 시도하면 같은 검색어로 요청하고 로딩을 거쳐 성공한다")
    func retrySucceeds() async throws {
        let viewModel = makeViewModel()
        let page = RepositorySearchPage.sample(count: 2)

        let first = viewModel.search(swift)
        await service.waitForRequests(1)
        await service.respond(to: 0, with: .failure(RepositorySearchError.network))
        await first.value

        let second = try #require(viewModel.retry())
        #expect(viewModel.state == .loading)
        await service.waitForRequests(2)
        await service.respond(to: 1, with: .success(page))
        await second.value

        #expect(viewModel.state == loaded(page))
        #expect(await service.requests == [
            .init(keyword: swift, page: 1),
            .init(keyword: swift, page: 1),
        ])
    }

    @Test("실패 상태가 아니면 다시 시도는 아무것도 하지 않는다")
    func retryOnlyAfterFailure() async {
        let viewModel = makeViewModel()
        let page = RepositorySearchPage.sample(count: 2)

        #expect(viewModel.retry() == nil)

        let task = viewModel.search(swift)
        #expect(viewModel.retry() == nil)
        await service.waitForRequests(1)
        await service.respond(to: 0, with: .success(page))
        await task.value
        #expect(viewModel.retry() == nil)

        #expect(viewModel.state == loaded(page))
        #expect(await service.requests.count == 1)
    }

    // MARK: 이전 요청 취소

    @Test("새로 검색하면 이전 요청의 작업을 취소한다")
    func newSearchCancelsPrevious() async {
        let viewModel = makeViewModel()

        let first = viewModel.search(swift)
        await service.waitForRequests(1)
        let second = viewModel.search(kotlin)

        #expect(first.isCancelled)
        #expect(!second.isCancelled)
        #expect(viewModel.state == .loading)

        await service.waitForRequests(2)
        await service.respond(to: 0, with: .failure(CancellationError()))
        await service.respond(to: 1, with: .success(.sample(count: 0)))
        await first.value
        await second.value
    }

    @Test("취소를 무시하고 늦게 온 이전 응답은 새 결과를 덮지 않는다")
    func lateResponseIsDropped() async {
        let viewModel = makeViewModel()
        let old = RepositorySearchPage.sample(count: 1, prefix: "old")
        let new = RepositorySearchPage.sample(count: 2, prefix: "new")

        let first = viewModel.search(swift)
        await service.waitForRequests(1)
        let second = viewModel.search(kotlin)
        await service.waitForRequests(2)

        await service.respond(to: 1, with: .success(new))
        await second.value
        await service.respond(to: 0, with: .success(old))
        await first.value

        #expect(viewModel.state == loaded(new))
    }

    @Test("이전 응답이 먼저 와도 새 요청은 로딩으로 남는다")
    func earlyOldResponseKeepsLoading() async {
        let viewModel = makeViewModel()
        let new = RepositorySearchPage.sample(count: 2, prefix: "new")

        let first = viewModel.search(swift)
        await service.waitForRequests(1)
        let second = viewModel.search(kotlin)
        await service.waitForRequests(2)

        await service.respond(to: 0, with: .failure(RepositorySearchError.network))
        await first.value
        #expect(viewModel.state == .loading)

        await service.respond(to: 1, with: .success(new))
        await second.value
        #expect(viewModel.state == loaded(new))
    }

    @Test("같은 검색어를 다시 검색하면 다시 요청한다")
    func sameKeywordSearchesAgain() async {
        let viewModel = makeViewModel()
        let page = RepositorySearchPage.sample(count: 1)

        let first = viewModel.search(swift)
        await service.waitForRequests(1)
        await service.respond(to: 0, with: .success(page))
        await first.value

        let second = viewModel.search(swift)
        #expect(viewModel.state == .loading)
        await service.waitForRequests(2)
        await service.respond(to: 1, with: .success(page))
        await second.value

        #expect(await service.requests.count == 2)
    }

    // MARK: 그만두기

    @Test("검색을 그만두면 작업을 취소하고 처음 상태로 돌아간다")
    func cancelReturnsToIdle() async {
        let viewModel = makeViewModel()

        let task = viewModel.search(swift)
        await service.waitForRequests(1)
        viewModel.cancel()

        #expect(task.isCancelled)
        #expect(viewModel.state == .idle)

        await service.respond(to: 0, with: .failure(CancellationError()))
        await task.value
        #expect(viewModel.state == .idle)
    }

    @Test("그만둔 뒤 늦게 온 응답은 버린다")
    func responseAfterCancelIsDropped() async {
        let viewModel = makeViewModel()

        let task = viewModel.search(swift)
        await service.waitForRequests(1)
        viewModel.cancel()
        await service.respond(to: 0, with: .success(.sample(count: 3)))
        await task.value

        #expect(viewModel.state == .idle)
    }

    @Test("그만둔 뒤에는 다시 시도할 검색어가 없다")
    func retryAfterCancelDoesNothing() async {
        let viewModel = makeViewModel()

        let task = viewModel.search(swift)
        await service.waitForRequests(1)
        await service.respond(to: 0, with: .failure(RepositorySearchError.network))
        await task.value
        viewModel.cancel()

        #expect(viewModel.retry() == nil)
        #expect(viewModel.state == .idle)
    }

    @Test("결과를 보다가 그만두면 결과를 비운다")
    func cancelClearsResults() async {
        let viewModel = makeViewModel()

        let task = viewModel.search(swift)
        await service.waitForRequests(1)
        await service.respond(to: 0, with: .success(.sample(count: 3)))
        await task.value
        viewModel.cancel()

        #expect(viewModel.state == .idle)
    }
}
