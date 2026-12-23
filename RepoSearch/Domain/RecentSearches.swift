//
//  RecentSearches.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation

/// 최근 검색어 목록과 그 규칙.
///
/// - 검색 시각 내림차순으로 정렬한다. 시각이 같으면 나중에 추가한 것이 앞이다.
/// - 최대 `maxCount`개. 넘으면 시각이 가장 이른 항목이 빠진다.
/// - 대소문자만 다른 검색어는 하나로 보고, 표기와 시각은 가장 최근 것을 쓴다.
struct RecentSearches: Equatable, Sendable {
    static let maxCount = 10

    private(set) var items: [RecentSearch]

    init() {
        items = []
    }

    /// 저장된 항목으로 복원한다. 규칙에 안 맞는 데이터는 규칙을 다시 적용해 정리한다.
    /// 시각이 같은 항목은 받은 순서를 유지한다.
    init(restoring stored: [RecentSearch]) {
        var restored: [RecentSearch] = []
        // sorted(by:)는 안정 정렬이 보장되지 않으므로 받은 순서를 두 번째 기준으로 쓴다.
        let ordered = stored.enumerated().sorted { lhs, rhs in
            if lhs.element.searchedAt != rhs.element.searchedAt {
                return lhs.element.searchedAt > rhs.element.searchedAt
            }
            return lhs.offset < rhs.offset
        }
        for (_, item) in ordered where restored.count < Self.maxCount {
            if !restored.contains(where: { $0.keyword.isSameKeyword(as: item.keyword) }) {
                restored.append(item)
            }
        }
        items = restored
    }

    /// 검색어를 추가한다. 이미 있는 검색어면 표기와 시각을 새 값으로 바꾼다.
    mutating func add(_ keyword: SearchKeyword, at date: Date) {
        remove(keyword)
        let index = items.firstIndex { $0.searchedAt <= date } ?? items.endIndex
        items.insert(RecentSearch(keyword: keyword, searchedAt: date), at: index)
        if items.count > Self.maxCount {
            items.removeLast(items.count - Self.maxCount)
        }
    }

    /// 자동완성 제안. `keyword`가 들어 있는 검색어를 목록 순서 그대로 돌려준다(대소문자 무시).
    func suggestions(matching keyword: SearchKeyword) -> [RecentSearch] {
        items.filter { $0.keyword.range(of: keyword) != nil }
    }

    mutating func remove(_ keyword: SearchKeyword) {
        items.removeAll { $0.keyword.isSameKeyword(as: keyword) }
    }

    mutating func removeAll() {
        items.removeAll()
    }
}
