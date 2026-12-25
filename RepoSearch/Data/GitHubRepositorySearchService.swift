//
//  GitHubRepositorySearchService.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation
import os

/// GitHub 검색 API를 인증 없이 호출한다.
struct GitHubRepositorySearchService: RepositorySearchService {
    /// 한 페이지의 항목 수. API 기본값과 같지만 기본값이 바뀌어도 페이지 계산이 어긋나지 않게 명시한다.
    static let perPage = 30

    /// 요청 제한 시간(초). 기본값(60초)을 두면 응답 없이 멈춘 요청이 그동안 로딩으로만 보인다.
    /// 이 시간 안에 오지 않으면 네트워크 에러로 끝내 사용자가 다시 시도할 수 있게 한다.
    static let timeout: TimeInterval = 15

    private static let endpoint = "https://api.github.com/search/repositories"

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "RepoSearch",
        category: "RepositorySearchService"
    )

    private let session: URLSession
    private let now: @Sendable () -> Date

    /// - Parameter now: 현재 시각. `retry-after`(초)를 시각으로 바꿀 때 쓴다.
    init(session: URLSession, now: @escaping @Sendable () -> Date = { Date() }) {
        self.session = session
        self.now = now
    }

    func search(_ keyword: SearchKeyword, page: Int) async throws -> RepositorySearchPage {
        let request = try Self.makeRequest(keyword: keyword, page: page)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            // 취소는 실패가 아니다. 호출자가 에러 화면으로 처리하지 않게 구분해서 올린다.
            throw CancellationError()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            Self.logger.error("검색 요청 실패: \(String(describing: error))")
            throw RepositorySearchError.network
        }

        guard let http = response as? HTTPURLResponse else {
            throw RepositorySearchError.invalidResponse
        }

        switch http.statusCode {
        case 200..<300:
            return try Self.decode(data)
        case 429:
            throw RepositorySearchError.rateLimited(retryAt: retryDate(from: http))
        case 403 where Self.isRateLimited(http):
            throw RepositorySearchError.rateLimited(retryAt: retryDate(from: http))
        case 422:
            throw RepositorySearchError.requestRejected
        default:
            throw RepositorySearchError.server(statusCode: http.statusCode)
        }
    }

    private static func makeRequest(keyword: SearchKeyword, page: Int) throws -> URLRequest {
        guard var components = URLComponents(string: endpoint) else {
            throw RepositorySearchError.invalidResponse
        }
        components.queryItems = [
            URLQueryItem(name: "q", value: keyword.text),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "per_page", value: String(perPage)),
        ]
        // URLComponents는 `+`를 그대로 둔다. 서버는 쿼리의 `+`를 공백으로 읽으므로
        // 바꾸지 않으면 "c++"가 "c"로 검색된다.
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")

        guard let url = components.url else {
            throw RepositorySearchError.invalidResponse
        }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        return request
    }

    private static func decode(_ data: Data) throws -> RepositorySearchPage {
        do {
            return try JSONDecoder().decode(SearchResponseDTO.self, from: data).toDomain()
        } catch {
            logger.error("검색 응답 디코딩 실패: \(String(describing: error))")
            throw RepositorySearchError.invalidResponse
        }
    }

    /// 403은 권한 문제에도 쓰인다. 한도 초과는 헤더로 구분한다.
    private static func isRateLimited(_ response: HTTPURLResponse) -> Bool {
        response.value(forHTTPHeaderField: "retry-after") != nil
            || response.value(forHTTPHeaderField: "x-ratelimit-remaining") == "0"
    }

    /// `retry-after`(초)가 있으면 그것을, 없으면 `x-ratelimit-reset`(유닉스 시각)을 쓴다.
    private func retryDate(from response: HTTPURLResponse) -> Date? {
        if let seconds = response.value(forHTTPHeaderField: "retry-after").flatMap(TimeInterval.init) {
            return now().addingTimeInterval(seconds)
        }
        if let reset = response.value(forHTTPHeaderField: "x-ratelimit-reset").flatMap(TimeInterval.init) {
            return Date(timeIntervalSince1970: reset)
        }
        return nil
    }
}

/// 응답 형식. 쓰는 필드만 읽는다.
private struct SearchResponseDTO: Decodable {
    let totalCount: Int
    let items: [RepositoryDTO]

    enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case items
    }

    func toDomain() -> RepositorySearchPage {
        RepositorySearchPage(totalCount: totalCount, repositories: items.map { $0.toDomain() })
    }
}

private struct RepositoryDTO: Decodable {
    let id: Int
    let name: String
    let htmlURL: URL
    let owner: OwnerDTO

    enum CodingKeys: String, CodingKey {
        case id, name, owner
        case htmlURL = "html_url"
    }

    func toDomain() -> Repository {
        Repository(
            id: id,
            name: name,
            ownerLogin: owner.login,
            avatarURL: owner.avatarURL,
            htmlURL: htmlURL
        )
    }
}

private struct OwnerDTO: Decodable {
    let login: String
    let avatarURL: URL

    enum CodingKeys: String, CodingKey {
        case login
        case avatarURL = "avatar_url"
    }
}
