//
//  StubRepositorySearchService.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

#if DEBUG
import Foundation

/// 네트워크 없이 시나리오대로 답하는 검색 Service. 디버그 빌드에만 있다.
///
/// 화면 확인과 UI 테스트에 쓴다. 실제 Service(주소 조립, 디코딩, 헤더 해석)는 지나가지 않는다.
struct StubRepositorySearchService: RepositorySearchService {
    /// 실제 API가 내주는 건수의 상한. 이 뒤에서 시작하는 페이지는 실제 API처럼 거절한다.
    static let availableLimit = 1_000

    let scenario: StubSearchScenario
    var now: @Sendable () -> Date = { Date() }

    func search(_ keyword: SearchKeyword, page: Int) async throws -> RepositorySearchPage {
        if scenario.delay > 0 {
            try await Task.sleep(for: .seconds(scenario.delay))
        }
        try Task.checkCancellation()

        if page == scenario.failPage {
            switch scenario.failure {
            case .network:
                throw RepositorySearchError.network
            case .rateLimited:
                throw RepositorySearchError.rateLimited(retryAt: now().addingTimeInterval(60))
            case .hang:
                // 취소될 때까지 답하지 않는다. 취소되면 sleep이 CancellationError를 던진다.
                while true {
                    try await Task.sleep(for: .seconds(3_600))
                }
            }
        }

        let start = (max(1, page) - 1) * scenario.pageSize
        guard start < Self.availableLimit else {
            throw RepositorySearchError.requestRejected
        }
        let count = max(0, min(scenario.pageSize, scenario.total - start))
        let repositories = (0..<count).map { offset in
            let number = start + offset + 1
            return Repository(
                id: number,
                name: "\(keyword.text)-\(number)",
                ownerLogin: "owner\(number)",
                avatarURL: URL(string: "https://stub.invalid/avatar/\(number)")!,
                htmlURL: URL(string: "https://github.com/apple/swift")!
            )
        }
        return RepositorySearchPage(totalCount: scenario.total, repositories: repositories)
    }
}
#endif
