//
//  SearchErrorMessage.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation

/// 검색 에러를 사용자에게 보여 줄 문구로 바꾼다.
enum SearchErrorMessage {
    /// - Parameter now: 요청 한도가 풀릴 때까지 남은 시간을 계산하는 기준 시각.
    static func text(for error: RepositorySearchError, now: Date) -> String {
        switch error {
        case .network:
            "네트워크 연결을 확인해 주세요"
        case .rateLimited(let retryAt):
            rateLimitedText(retryAt: retryAt, now: now)
        case .requestRejected:
            // 첫 페이지의 거절은 검색어 문제다. 다음 페이지의 거절은 끝으로 처리해서 여기 오지 않는다(D-54).
            "검색어를 확인해 주세요"
        case .server, .invalidResponse:
            "문제가 발생했습니다"
        }
    }

    /// 같은 요청을 다시 보내도 결과가 같은 에러에는 다시 시도 버튼을 두지 않는다.
    static func canRetry(_ error: RepositorySearchError) -> Bool {
        error != .requestRejected
    }

    /// 검색 한도는 1분 단위로 풀리므로 남은 시간을 초로 알려 준다.
    /// 1분을 넘는 것은 서버가 더 길게 기다리라고 한 경우뿐이고, 그때는 분으로 올림한다.
    private static func rateLimitedText(retryAt: Date?, now: Date) -> String {
        guard let retryAt else {
            return "요청이 많습니다. 잠시 후 다시 시도해 주세요"
        }
        let seconds = Int(retryAt.timeIntervalSince(now).rounded(.up))
        if seconds <= 0 {
            return "요청이 많습니다. 다시 시도해 주세요"
        }
        if seconds <= 60 {
            return "요청이 많습니다. \(seconds)초 후에 다시 시도해 주세요"
        }
        let minutes = (seconds + 59) / 60
        return "요청이 많습니다. \(minutes)분 후에 다시 시도해 주세요"
    }
}
