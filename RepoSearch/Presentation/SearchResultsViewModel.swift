//
//  SearchResultsViewModel.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
import Observation

/// 검색 결과의 상태. 요청을 시작하고, 이전 요청을 취소하고, 실패하면 다시 시도한다.
@MainActor
@Observable
final class SearchResultsViewModel {
    enum State: Equatable {
        /// 검색하지 않았거나 검색을 그만뒀다.
        case idle
        case loading
        /// `totalCount`는 화면 표시에만 쓴다(D-15).
        case loaded(totalCount: Int, repositories: [Repository])
        case empty
        case failed(RepositorySearchError)
    }

    private(set) var state: State = .idle

    private let service: any RepositorySearchService
    private var keyword: SearchKeyword?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// 요청마다 하나씩 늘린다. 응답이 왔을 때 번호가 다르면 이전 요청의 응답이므로 버린다.
    /// Service가 취소를 무시하고 늦게 답해도 새 결과를 덮지 않는다.
    @ObservationIgnored private var requestNumber = 0

    init(service: any RepositorySearchService) {
        self.service = service
    }

    /// 검색어의 첫 페이지를 요청한다. 진행 중인 요청이 있으면 취소한다.
    /// - Returns: 요청이 끝날 때까지 기다릴 수 있는 작업. 화면은 쓰지 않는다.
    @discardableResult
    func search(_ keyword: SearchKeyword) -> Task<Void, Never> {
        self.keyword = keyword
        return start(keyword)
    }

    /// 실패한 검색을 같은 검색어로 다시 요청한다. 실패 상태가 아니면 아무것도 하지 않는다.
    @discardableResult
    func retry() -> Task<Void, Never>? {
        guard case .failed = state, let keyword else { return nil }
        return start(keyword)
    }

    /// 검색을 그만둔다. 진행 중인 요청을 취소하고 결과를 비운다.
    func cancel() {
        task?.cancel()
        task = nil
        requestNumber += 1
        keyword = nil
        state = .idle
    }

    private func start(_ keyword: SearchKeyword) -> Task<Void, Never> {
        task?.cancel()
        requestNumber += 1
        let number = requestNumber
        state = .loading

        let task = Task {
            let result: State
            do {
                let page = try await service.search(keyword, page: 1)
                result = page.repositories.isEmpty
                    ? .empty
                    : .loaded(totalCount: page.totalCount, repositories: page.repositories)
            } catch let error as RepositorySearchError {
                result = .failed(error)
            } catch is CancellationError {
                // 취소는 실패가 아니다(D-53). 취소한 쪽이 이미 상태를 바꿨다.
                return
            } catch {
                // Service 프로토콜이 약속하지 않은 에러. 로딩에 머물지 않게 실패로 보낸다.
                result = .failed(.invalidResponse)
            }
            guard number == requestNumber else { return }
            state = result
        }
        self.task = task
        return task
    }
}
