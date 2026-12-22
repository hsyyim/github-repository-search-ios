//
//  RepositorySearchService.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation

/// 검색어로 저장소를 찾는다.
protocol RepositorySearchService: Sendable {
    /// - Parameter page: 1부터 센다.
    /// - Throws: 실패하면 `RepositorySearchError`. 작업이 취소되면 `CancellationError`.
    func search(_ keyword: SearchKeyword, page: Int) async throws -> RepositorySearchPage
}

enum RepositorySearchError: Error, Equatable {
    /// 서버에 닿지 못했다(오프라인, 시간 초과 등).
    case network
    /// 요청 한도를 넘었다. 서버가 알려 준 경우 다시 요청할 수 있는 시각이 들어 있다.
    case rateLimited(retryAt: Date?)
    /// 서버가 요청을 처리할 수 없다고 답했다(422).
    /// 검색어가 너무 길거나, API가 내주는 범위 밖의 페이지를 요청했을 때다.
    /// 상태 코드로는 둘을 구분할 수 없으므로 어느 쪽인지는 호출자가 요청한 페이지로 판단한다.
    case requestRejected
    /// 그 밖의 실패 응답.
    case server(statusCode: Int)
    /// 응답을 읽을 수 없다.
    case invalidResponse
}
