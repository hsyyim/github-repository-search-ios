//
//  UserDefaultsRecentSearchStore.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation
import os

/// 최근 검색어를 UserDefaults에 JSON으로 저장한다.
struct UserDefaultsRecentSearchStore: RecentSearchStore {
    static let defaultKey = "recentSearches"

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "RepoSearch",
        category: "RecentSearchStore"
    )

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String = UserDefaultsRecentSearchStore.defaultKey) {
        self.defaults = defaults
        self.key = key
    }

    func load() throws -> RecentSearches {
        guard let stored = defaults.object(forKey: key) else {
            return RecentSearches()
        }
        guard let data = stored as? Data else {
            Self.logger.error("최근 검색어가 Data가 아닌 형식으로 저장되어 있다")
            throw RecentSearchStoreError.corrupted
        }
        do {
            let records = try JSONDecoder().decode([StoredRecentSearch].self, from: data)
            return RecentSearches(restoring: records.compactMap { $0.toDomain() })
        } catch {
            Self.logger.error("최근 검색어 디코딩 실패: \(String(describing: error))")
            throw RecentSearchStoreError.corrupted
        }
    }

    func save(_ searches: RecentSearches) throws {
        let records = searches.items.map(StoredRecentSearch.init)
        defaults.set(try JSONEncoder().encode(records), forKey: key)
    }
}

/// 저장 형식. Domain 타입의 이름이 바뀌어도 저장된 데이터가 깨지지 않게 따로 둔다.
private struct StoredRecentSearch: Codable {
    let keyword: String
    let searchedAt: Date

    init(_ search: RecentSearch) {
        keyword = search.keyword.text
        searchedAt = search.searchedAt
    }

    /// 검색어로 쓸 수 없는 값(공백뿐)이면 nil.
    func toDomain() -> RecentSearch? {
        SearchKeyword(keyword).map { RecentSearch(keyword: $0, searchedAt: searchedAt) }
    }
}
