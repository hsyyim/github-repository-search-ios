//
//  RecentSearchesTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation
import Testing
@testable import RepoSearch

private func keyword(_ text: String) throws -> SearchKeyword {
    try #require(SearchKeyword(text))
}

/// 기준 시각에서 `offset`초 뒤.
private func time(_ offset: TimeInterval) -> Date {
    Date(timeIntervalSince1970: 1_800_000_000 + offset)
}

/// "k1" ~ "k10"을 시각 1 ~ 10으로 넣은 목록. 맨 앞이 "k10", 맨 뒤가 "k1"이다.
private func fullSearches() throws -> RecentSearches {
    var searches = RecentSearches()
    for number in 1...RecentSearches.maxCount {
        searches.add(try keyword("k\(number)"), at: time(TimeInterval(number)))
    }
    return searches
}

private func texts(_ searches: RecentSearches) -> [String] {
    searches.items.map(\.keyword.text)
}

@Suite("최근 검색어 추가")
struct RecentSearchesAddTests {
    @Test("빈 목록에 추가하면 검색어와 시각이 들어간다")
    func addsToEmpty() throws {
        var searches = RecentSearches()
        searches.add(try keyword("swift"), at: time(1))

        #expect(searches.items == [RecentSearch(keyword: try keyword("swift"), searchedAt: time(1))])
    }

    @Test("시각이 늦은 것이 앞에 온다")
    func ordersByDateDescending() throws {
        var searches = RecentSearches()
        searches.add(try keyword("a"), at: time(1))
        searches.add(try keyword("b"), at: time(2))
        searches.add(try keyword("c"), at: time(3))

        #expect(texts(searches) == ["c", "b", "a"])
    }

    @Test("이른 시각으로 추가하면 시각 순서에 맞는 자리에 들어간다")
    func insertsEarlierDateInOrder() throws {
        var searches = RecentSearches()
        searches.add(try keyword("a"), at: time(1))
        searches.add(try keyword("c"), at: time(3))
        searches.add(try keyword("b"), at: time(2))

        #expect(texts(searches) == ["c", "b", "a"])
    }

    @Test("시각이 같으면 나중에 추가한 것이 앞에 온다")
    func putsLaterAddedFirstOnTie() throws {
        var searches = RecentSearches()
        searches.add(try keyword("a"), at: time(1))
        searches.add(try keyword("b"), at: time(1))

        #expect(texts(searches) == ["b", "a"])
    }

    @Test("10개에서 새 검색어를 추가하면 시각이 가장 이른 항목이 빠진다")
    func dropsOldestWhenFull() throws {
        var searches = try fullSearches()
        searches.add(try keyword("new"), at: time(11))

        #expect(searches.items.count == RecentSearches.maxCount)
        #expect(texts(searches).first == "new")
        #expect(!texts(searches).contains("k1"))
        #expect(texts(searches).last == "k2")
    }

    @Test("같은 표기를 다시 추가하면 시각이 갱신되어 맨 앞으로 온다")
    func refreshesExistingKeyword() throws {
        var searches = RecentSearches()
        searches.add(try keyword("a"), at: time(1))
        searches.add(try keyword("b"), at: time(2))
        searches.add(try keyword("a"), at: time(3))

        #expect(texts(searches) == ["a", "b"])
        #expect(searches.items.first?.searchedAt == time(3))
    }

    @Test("대소문자만 다른 검색어를 추가하면 표기와 시각이 새 값으로 바뀐다")
    func replacesNotationOnCaseOnlyDifference() throws {
        var searches = RecentSearches()
        searches.add(try keyword("Swift"), at: time(1))
        searches.add(try keyword("swift"), at: time(2))

        #expect(searches.items == [RecentSearch(keyword: try keyword("swift"), searchedAt: time(2))])
    }

    @Test("10개에서 기존 검색어를 다시 추가하면 아무것도 빠지지 않는다")
    func keepsAllWhenRefreshingInFullList() throws {
        var searches = try fullSearches()
        searches.add(try keyword("k1"), at: time(11))

        #expect(searches.items.count == RecentSearches.maxCount)
        #expect(texts(searches) == ["k1", "k10", "k9", "k8", "k7", "k6", "k5", "k4", "k3", "k2"])
    }

    @Test("앞뒤 공백만 다른 입력은 기존 검색어와 중복으로 처리된다")
    func treatsTrimmedInputAsDuplicate() throws {
        var searches = RecentSearches()
        searches.add(try keyword("swift"), at: time(1))
        searches.add(try keyword("swift "), at: time(2))

        #expect(texts(searches) == ["swift"])
    }
}

@Suite("최근 검색어 삭제")
struct RecentSearchesRemoveTests {
    @Test("개별 삭제는 그 항목만 지우고 나머지 순서를 유지한다")
    func removesOnlyTarget() throws {
        var searches = RecentSearches()
        searches.add(try keyword("a"), at: time(1))
        searches.add(try keyword("b"), at: time(2))
        searches.add(try keyword("c"), at: time(3))
        searches.remove(try keyword("b"))

        #expect(texts(searches) == ["c", "a"])
    }

    @Test("목록에 없는 검색어를 삭제해도 변화가 없다")
    func ignoresMissingKeyword() throws {
        var searches = RecentSearches()
        searches.add(try keyword("a"), at: time(1))
        let before = searches
        searches.remove(try keyword("z"))

        #expect(searches == before)
    }

    @Test("대소문자가 다른 표기로 삭제해도 지워진다")
    func removesCaseInsensitively() throws {
        var searches = RecentSearches()
        searches.add(try keyword("Swift"), at: time(1))
        searches.remove(try keyword("SWIFT"))

        #expect(searches.items.isEmpty)
    }

    @Test("전체 삭제는 빈 목록을 만든다")
    func removesAll() throws {
        var searches = try fullSearches()
        searches.removeAll()

        #expect(searches.items.isEmpty)
    }

    @Test("빈 목록을 전체 삭제해도 빈 목록이다")
    func removesAllOnEmpty() {
        var searches = RecentSearches()
        searches.removeAll()

        #expect(searches.items.isEmpty)
    }
}

@Suite("저장된 항목으로 복원")
struct RecentSearchesRestoreTests {
    @Test("순서가 섞인 항목은 시각 내림차순으로 정렬된다")
    func sortsByDateDescending() throws {
        let searches = RecentSearches(restoring: [
            RecentSearch(keyword: try keyword("b"), searchedAt: time(2)),
            RecentSearch(keyword: try keyword("c"), searchedAt: time(3)),
            RecentSearch(keyword: try keyword("a"), searchedAt: time(1)),
        ])

        #expect(texts(searches) == ["c", "b", "a"])
    }

    @Test("10개가 넘으면 시각이 늦은 10개만 남는다")
    func keepsLatestTen() throws {
        let stored = try (1...12).map { number in
            RecentSearch(keyword: try keyword("k\(number)"), searchedAt: time(TimeInterval(number)))
        }
        let searches = RecentSearches(restoring: stored)

        #expect(searches.items.count == RecentSearches.maxCount)
        #expect(texts(searches).first == "k12")
        #expect(texts(searches).last == "k3")
    }

    @Test("대소문자만 다른 중복은 시각이 늦은 쪽만 남는다")
    func keepsLatestOfDuplicates() throws {
        let searches = RecentSearches(restoring: [
            RecentSearch(keyword: try keyword("Swift"), searchedAt: time(1)),
            RecentSearch(keyword: try keyword("swift"), searchedAt: time(2)),
        ])

        #expect(searches.items == [RecentSearch(keyword: try keyword("swift"), searchedAt: time(2))])
    }

    @Test("시각이 같은 항목은 받은 순서를 유지한다")
    func keepsGivenOrderOnTie() throws {
        let stored = [
            RecentSearch(keyword: try keyword("b"), searchedAt: time(1)),
            RecentSearch(keyword: try keyword("a"), searchedAt: time(1)),
        ]

        #expect(RecentSearches(restoring: stored).items == stored)
    }
}

@Suite("자동완성 제안")
struct RecentSearchesSuggestionTests {
    /// 맨 앞부터 "Kotlin", "RxSwift", "swiftui", "Swift".
    private func searches() throws -> RecentSearches {
        var searches = RecentSearches()
        for (offset, text) in ["Swift", "swiftui", "RxSwift", "Kotlin"].enumerated() {
            searches.add(try keyword(text), at: time(TimeInterval(offset)))
        }
        return searches
    }

    private func texts(_ suggestions: [RecentSearch]) -> [String] {
        suggestions.map(\.keyword.text)
    }

    @Test("입력한 글자가 들어 있는 검색어를 대소문자 무시로 고르고 목록 순서를 유지한다")
    func matchesContaining() throws {
        let suggestions = try searches().suggestions(matching: try keyword("SWIFT"))

        #expect(texts(suggestions) == ["RxSwift", "swiftui", "Swift"])
    }

    @Test("검색 시각을 함께 돌려준다")
    func keepsDates() throws {
        let suggestions = try searches().suggestions(matching: try keyword("rx"))

        #expect(suggestions == [RecentSearch(keyword: try keyword("RxSwift"), searchedAt: time(2))])
    }

    @Test("들어 있는 검색어가 없으면 비어 있다")
    func matchesNothing() throws {
        #expect(try searches().suggestions(matching: try keyword("objc")).isEmpty)
    }

    @Test("목록이 비어 있으면 비어 있다")
    func emptySearches() throws {
        #expect(RecentSearches().suggestions(matching: try keyword("swift")).isEmpty)
    }
}
