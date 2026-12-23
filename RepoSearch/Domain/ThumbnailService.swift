//
//  ThumbnailService.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation

/// 썸네일 이미지를 내려받는다.
protocol ThumbnailService: Sendable {
    /// - Parameter url: 이미지 주소. 얼마나 작은 이미지를 요청할지는 구현이 정한다.
    /// - Returns: 이미지 파일의 바이트. 디코딩은 호출자가 한다.
    /// - Throws: 실패하면 `ThumbnailError`. 작업이 취소되면 `CancellationError`.
    func data(for url: URL) async throws -> Data
}

enum ThumbnailError: Error, Equatable {
    /// 서버에 닿지 못했다.
    case network
    /// 서버가 이미지를 주지 않았다(200번대가 아닌 응답).
    case badResponse
}
