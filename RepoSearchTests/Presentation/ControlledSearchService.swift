//
//  ControlledSearchService.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
@testable import RepoSearch

/// 테스트가 응답 시점을 정하는 검색 Service.
///
/// 요청은 `respond(to:with:)`를 부를 때까지 끝나지 않는다. 작업이 취소되어도 스스로 끝내지 않으므로
/// 취소를 무시하고 늦게 답하는 Service를 흉내 낼 수 있다.
/// `immediate`를 주면 기다리지 않고 그 값으로 바로 답한다.
actor ControlledSearchService: RepositorySearchService {
    struct Request: Equatable {
        let keyword: SearchKeyword
        let page: Int
    }

    private(set) var requests: [Request] = []

    private let immediate: Result<RepositorySearchPage, any Error>?
    private var pending: [Int: CheckedContinuation<RepositorySearchPage, any Error>] = [:]
    private var waiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    init(immediate: Result<RepositorySearchPage, any Error>? = nil) {
        self.immediate = immediate
    }

    func search(_ keyword: SearchKeyword, page: Int) async throws -> RepositorySearchPage {
        let index = requests.count
        requests.append(Request(keyword: keyword, page: page))
        defer { resumeWaiters() }
        if let immediate {
            return try immediate.get()
        }
        return try await withCheckedThrowingContinuation { continuation in
            pending[index] = continuation
            resumeWaiters()
        }
    }

    /// 요청이 `count`개 들어올 때까지 기다린다.
    func waitForRequests(_ count: Int) async {
        guard requests.count < count else { return }
        await withCheckedContinuation { continuation in
            waiters.append((count, continuation))
        }
    }

    /// `index`번째(0부터) 요청에 답한다.
    func respond(to index: Int, with result: Result<RepositorySearchPage, any Error>) {
        pending.removeValue(forKey: index)?.resume(with: result)
    }

    private func resumeWaiters() {
        let ready = waiters.filter { $0.count <= requests.count }
        waiters.removeAll { $0.count <= requests.count }
        for waiter in ready {
            waiter.continuation.resume()
        }
    }
}

extension RepositorySearchPage {
    /// 저장소 `count`개가 든 페이지. 식별자는 `firstID`부터 차례로 붙는다.
    static func sample(
        count: Int,
        totalCount: Int? = nil,
        prefix: String = "repo",
        firstID: Int = 0
    ) -> RepositorySearchPage {
        let repositories = (firstID..<firstID + count).map { index in
            Repository(
                id: index,
                name: "\(prefix)\(index)",
                ownerLogin: "owner\(index)",
                avatarURL: URL(string: "https://example.com/avatar/\(index)")!,
                htmlURL: URL(string: "https://example.com/\(prefix)\(index)")!
            )
        }
        return RepositorySearchPage(totalCount: totalCount ?? count, repositories: repositories)
    }
}
