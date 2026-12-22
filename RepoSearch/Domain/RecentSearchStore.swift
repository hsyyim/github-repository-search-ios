//
//  RecentSearchStore.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation

/// 최근 검색어를 읽고 쓴다.
///
/// `Sendable`을 요구하지 않는다. 호출자는 메인 액터의 ViewModel 하나이고, 구현체가 쓰는
/// `UserDefaults`가 `Sendable`이 아니다. 다른 액터에서 필요해지면 비동기 프로토콜로 바꾼다.
protocol RecentSearchStore {
    /// 저장된 것이 없으면 빈 목록을 돌려준다.
    /// 저장된 데이터를 읽을 수 없으면 `RecentSearchStoreError.corrupted`를 던진다.
    func load() throws -> RecentSearches

    func save(_ searches: RecentSearches) throws
}

enum RecentSearchStoreError: Error, Equatable {
    /// 저장된 데이터가 있지만 읽을 수 없다. "데이터 없음"과 구분한다.
    case corrupted
}
