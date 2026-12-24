//
//  GitHubThumbnailService.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation

/// GitHub 아바타를 작은 크기로 내려받는다.
struct GitHubThumbnailService: ThumbnailService {
    /// 요청하는 이미지의 한 변(픽셀). 기본 글자 크기의 40pt 자리를 3배율까지 채운다.
    /// 큰 글자 크기에서는 자리가 56pt까지 커져 조금 확대해 그린다(D-89).
    static let pixelSize = 120

    /// 요청 제한 시간(초). 응답이 2KB 안팎이라 이 안에 오지 않으면 멈춘 것으로 보고 실패시킨다.
    /// 기본값(60초)을 두면 멈춘 요청이 그동안 회색 원으로 남고 다시 시도도 늦어진다.
    static let timeout: TimeInterval = 10

    private let session: URLSession

    init(session: URLSession) {
        self.session = session
    }

    func data(for url: URL) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            let request = URLRequest(url: Self.sized(url), timeoutInterval: Self.timeout)
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ThumbnailError.network
        }

        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ThumbnailError.badResponse
        }
        return data
    }

    /// 크기 파라미터 `s`를 붙인다. 주소에 있던 다른 쿼리는 그대로 두고, 이미 `s`가 있으면 바꾼다.
    static func sized(_ url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        var items = (components.queryItems ?? []).filter { $0.name != "s" }
        items.append(URLQueryItem(name: "s", value: String(pixelSize)))
        components.queryItems = items
        return components.url ?? url
    }
}
