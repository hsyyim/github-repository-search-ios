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
        // 상한 뒤에서 시작하는 페이지는 실제 API처럼 거절한다.
        guard start < RepositorySearchPage.availableLimit else {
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
                // 없는 호스트라 웹 페이지 화면은 실패 화면이 된다. 스텁으로 띄운 앱이 실제 페이지를 부르지 않게 한다.
                htmlURL: URL(string: "https://stub.invalid/repository/\(number)")!
            )
        }
        let totalCount = scenario.total + (max(1, page) - 1) * scenario.totalStep
        return RepositorySearchPage(totalCount: totalCount, repositories: repositories)
    }
}
#endif
