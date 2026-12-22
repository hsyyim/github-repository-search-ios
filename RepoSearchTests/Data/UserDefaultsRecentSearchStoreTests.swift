//
//  UserDefaultsRecentSearchStoreTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation
import Testing
@testable import RepoSearch

/// 테스트마다 따로 만든 UserDefaults suite에서 실행하고, 끝나면 지운다.
@Suite("최근 검색어 Store (UserDefaults)")
final class UserDefaultsRecentSearchStoreTests {
    private let suiteName = "RepoSearchTests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let key = UserDefaultsRecentSearchStore.defaultKey

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeStore() -> UserDefaultsRecentSearchStore {
        UserDefaultsRecentSearchStore(defaults: defaults)
    }

    private func keyword(_ text: String) throws -> SearchKeyword {
        try #require(SearchKeyword(text))
    }

    private func time(_ offset: TimeInterval) -> Date {
        Date(timeIntervalSince1970: 1_800_000_000 + offset)
    }

    private func storeJSON(_ json: String) {
        defaults.set(Data(json.utf8), forKey: key)
    }

    @Test("저장한 목록을 읽으면 검색어, 시각, 순서가 같다")
    func roundTrips() throws {
        var searches = RecentSearches()
        searches.add(try keyword("swift"), at: time(1))
        searches.add(try keyword("한글 검색"), at: time(2.123456))
        searches.add(try keyword("Kotlin"), at: time(3))

        let store = makeStore()
        try store.save(searches)

        #expect(try store.load() == searches)
    }

    @Test("같은 suite로 Store를 새로 만들어도 읽힌다")
    func persistsAcrossInstances() throws {
        var searches = RecentSearches()
        searches.add(try keyword("swift"), at: time(1))
        try makeStore().save(searches)

        #expect(try makeStore().load() == searches)
    }

    @Test("저장된 것이 없으면 에러 없이 빈 목록이다")
    func loadsEmptyWhenNoData() throws {
        #expect(try makeStore().load() == RecentSearches())
    }

    @Test("JSON이 아닌 데이터는 손상으로 구분된다")
    func throwsOnInvalidJSON() {
        defaults.set(Data("not json".utf8), forKey: key)

        #expect(throws: RecentSearchStoreError.corrupted) {
            try self.makeStore().load()
        }
    }

    @Test("형식이 다른 JSON은 손상으로 구분된다")
    func throwsOnUnexpectedShape() {
        storeJSON(#"{"keyword":"swift"}"#)

        #expect(throws: RecentSearchStoreError.corrupted) {
            try self.makeStore().load()
        }
    }

    @Test("Data가 아닌 값이 저장되어 있으면 손상으로 구분된다")
    func throwsOnNonDataValue() {
        defaults.set("swift", forKey: key)

        #expect(throws: RecentSearchStoreError.corrupted) {
            try self.makeStore().load()
        }
    }

    @Test("빈 목록을 저장한 뒤 읽으면 빈 목록이다")
    func roundTripsEmpty() throws {
        var searches = RecentSearches()
        searches.add(try keyword("swift"), at: time(1))
        let store = makeStore()
        try store.save(searches)

        searches.removeAll()
        try store.save(searches)

        #expect(try store.load() == RecentSearches())
    }

    @Test("규칙에 안 맞는 저장 데이터는 에러 없이 정리되어 읽힌다")
    func normalizesStoredData() throws {
        // 11개(시각 1 ~ 11) + 대소문자만 다른 중복 1개 + 공백뿐인 항목 1개
        var records = (1...11).map { #"{"keyword":"k\#($0)","searchedAt":\#($0)}"# }
        records.append(#"{"keyword":"K11","searchedAt":0}"#)
        records.append(#"{"keyword":"   ","searchedAt":100}"#)
        storeJSON("[\(records.joined(separator: ","))]")

        let loaded = try makeStore().load()

        #expect(loaded.items.map(\.keyword.text) == ["k11", "k10", "k9", "k8", "k7", "k6", "k5", "k4", "k3", "k2"])
    }
}
