//
//  SearchResultsViewModel.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
import Observation

/// 검색 결과의 상태. 요청을 시작하고, 이전 요청을 취소하고, 실패하면 다시 시도한다.
/// 목록을 내려가면 다음 페이지를 미리 요청해 이어 붙인다.
@MainActor
@Observable
final class SearchResultsViewModel {
    enum State: Equatable {
        /// 검색하지 않았거나 검색을 그만뒀다.
        case idle
        case loading
        /// `totalCount`는 화면 표시에 쓴다. 가장 최근 응답의 값이다.
        case loaded(totalCount: Int, repositories: [Repository], nextPage: NextPage)
        case empty
        case failed(RepositorySearchError)
    }

    /// 다음 페이지의 상태. 첫 페이지를 불러온 뒤에만 있다.
    enum NextPage: Equatable {
        /// 더 있다. 기준 행이 나타나면 요청한다.
        case idle
        case loading
        /// 실패했다. 불러온 목록은 그대로이고, 사용자가 다시 시도해야 요청한다(D-78).
        case failed(RepositorySearchError)
        /// 더 없다.
        case finished
    }

    private(set) var state: State = .idle

    private let service: any RepositorySearchService
    private var keyword: SearchKeyword?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// 요청마다 하나씩 늘린다. 응답이 왔을 때 번호가 다르면 이전 요청의 응답이므로 버린다.
    /// Service가 취소를 무시하고 늦게 답해도 새 결과를 덮지 않는다.
    @ObservationIgnored private var requestNumber = 0

    /// 마지막으로 받은 페이지 번호.
    @ObservationIgnored private var page = 0
    /// 지금까지 받은 건수. 겹친 저장소를 빼기 전의 수이고, 끝인지는 이 값으로 판단한다(D-79).
    @ObservationIgnored private var receivedCount = 0
    /// 목록에 있는 저장소의 식별자. 페이지 사이에 겹친 저장소를 빼는 데 쓴다.
    @ObservationIgnored private var listedIDs: Set<Repository.ID> = []
    /// 이 행이 화면에 보이면 다음 페이지를 요청한다. 마지막으로 붙인 항목들의 절반 지점이다(D-78).
    /// View는 이 행 하나의 위치만 지켜보고, 보이면 `rowAppeared`로 알린다.
    private(set) var prefetchID: Repository.ID?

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

    /// 목록의 행이 화면에 보인다. 기준 행이고 다음 페이지가 대기 중이면 요청한다.
    /// 요청할지는 여기서 정하고, View는 보이는 행을 알리기만 한다(D-12).
    /// 행이 만들어진 것(`onAppear`)과 보이는 것은 다르다. View는 실제로 보일 때만 부른다.
    /// - Returns: 요청을 시작했으면 그 작업. 화면은 쓰지 않는다.
    @discardableResult
    func rowAppeared(_ id: Repository.ID) -> Task<Void, Never>? {
        guard id == prefetchID, case .loaded(_, _, .idle) = state else { return nil }
        return startNextPage()
    }

    /// 실패한 다음 페이지를 다시 요청한다. 다음 페이지가 실패 상태가 아니면 아무것도 하지 않는다.
    @discardableResult
    func retryNextPage() -> Task<Void, Never>? {
        guard case .loaded(_, _, .failed) = state else { return nil }
        return startNextPage()
    }

    /// 검색을 그만둔다. 진행 중인 요청을 취소하고 결과를 비운다.
    func cancel() {
        task?.cancel()
        task = nil
        requestNumber += 1
        keyword = nil
        resetPaging()
        state = .idle
    }

    private func start(_ keyword: SearchKeyword) -> Task<Void, Never> {
        task?.cancel()
        requestNumber += 1
        let number = requestNumber
        resetPaging()
        state = .loading

        let task = Task {
            let result: Result<RepositorySearchPage, RepositorySearchError>
            do {
                result = .success(try await service.search(keyword, page: 1))
            } catch let error as RepositorySearchError {
                result = .failure(error)
            } catch is CancellationError {
                // 취소는 실패가 아니다(D-53). 취소한 쪽이 이미 상태를 바꿨다.
                return
            } catch {
                // Service 프로토콜이 약속하지 않은 에러. 로딩에 머물지 않게 실패로 보낸다.
                result = .failure(.invalidResponse)
            }
            guard number == requestNumber else { return }

            switch result {
            case .success(let first) where first.repositories.isEmpty:
                state = .empty
            case .success(let first):
                page = 1
                receivedCount = first.repositories.count
                let repositories = appending(first.repositories, to: [])
                state = .loaded(
                    totalCount: first.totalCount,
                    repositories: repositories,
                    nextPage: isFinished(totalCount: first.totalCount) ? .finished : .idle
                )
            case .failure(let error):
                state = .failed(error)
            }
        }
        self.task = task
        return task
    }

    /// 다음 페이지를 요청해 목록에 붙인다. 불러온 목록은 실패해도 그대로 둔다.
    private func startNextPage() -> Task<Void, Never>? {
        guard case .loaded(let totalCount, let repositories, _) = state, let keyword else { return nil }
        // 새 검색이나 그만두기가 번호를 바꾼다. 그 뒤에 온 응답은 버린다.
        let number = requestNumber
        state = .loaded(totalCount: totalCount, repositories: repositories, nextPage: .loading)

        let task = Task {
            var totalCount = totalCount
            // 받은 페이지가 모두 이미 있는 저장소면 새 행이 없어 다음 요청이 일어나지 않는다.
            // 끝이 아니면 이어서 다음 페이지를 요청한다(D-79).
            while true {
                let nextPage: NextPage
                var added: [Repository] = []
                do {
                    let next = try await service.search(keyword, page: page + 1)
                    guard number == requestNumber else { return }
                    page += 1
                    receivedCount += next.repositories.count
                    totalCount = next.totalCount
                    added = next.repositories
                    nextPage = next.repositories.isEmpty || isFinished(totalCount: totalCount)
                        ? .finished
                        : .idle
                } catch RepositorySearchError.requestRejected {
                    // 2페이지 이상의 거절은 API가 내주는 범위를 넘었다는 뜻이다. 끝으로 본다(D-54).
                    nextPage = .finished
                } catch let error as RepositorySearchError {
                    nextPage = .failed(error)
                } catch is CancellationError {
                    return
                } catch {
                    nextPage = .failed(.invalidResponse)
                }
                guard number == requestNumber else { return }

                let countBefore = repositories.count
                let updated = appending(added, to: repositories)
                if nextPage == .idle, updated.count == countBefore {
                    continue
                }
                state = .loaded(totalCount: totalCount, repositories: updated, nextPage: nextPage)
                return
            }
        }
        self.task = task
        return task
    }

    /// 목록에 없는 저장소만 붙이고, 붙인 것이 있으면 기준 행을 그 절반 지점으로 옮긴다.
    private func appending(_ page: [Repository], to repositories: [Repository]) -> [Repository] {
        let added = page.filter { listedIDs.insert($0.id).inserted }
        guard !added.isEmpty else { return repositories }
        prefetchID = added[added.count / 2].id
        return repositories + added
    }

    /// 받을 수 있는 만큼 받았는지. 화면에 보이는 목록의 건수가 아니라 받은 건수로 본다.
    private func isFinished(totalCount: Int) -> Bool {
        receivedCount >= min(totalCount, RepositorySearchPage.availableLimit)
    }

    private func resetPaging() {
        page = 0
        receivedCount = 0
        listedIDs = []
        prefetchID = nil
    }
}
