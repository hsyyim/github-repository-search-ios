//
//  SearchViewModelTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation
import Testing
@testable import RepoSearch

/// 메모리에만 두는 Store. 저장 횟수를 세고, 읽기와 쓰기를 실패시킬 수 있다.
private final class FakeRecentSearchStore: RecentSearchStore {
    struct SaveFailure: Error {}

    var stored: RecentSearches
    var loadError: RecentSearchStoreError?
    var failsOnSave = false
    private(set) var saveCount = 0

    init(_ stored: RecentSearches = RecentSearches()) {
        self.stored = stored
    }

    func load() throws -> RecentSearches {
        if let loadError { throw loadError }
        return stored
    }

    func save(_ searches: RecentSearches) throws {
        if failsOnSave { throw SaveFailure() }
        saveCount += 1
        stored = searches
    }
}

@MainActor
// 요청을 기다리는 도우미에는 제한 시간이 없다. 회귀가 나면 멈추지 않고 실패하게 한다.
@Suite("검색 화면 ViewModel", .timeLimit(.minutes(1)))
struct SearchViewModelTests {
    private let store = FakeRecentSearchStore()
    private let service = ControlledSearchService(immediate: .success(.sample(count: 1)))
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func keyword(_ text: String) throws -> SearchKeyword {
        try #require(SearchKeyword(text))
    }

    /// `texts`의 앞쪽이 더 최근이 되도록 저장해 둔다.
    private func seed(_ texts: [String]) throws {
        var searches = RecentSearches()
        for (offset, text) in texts.reversed().enumerated() {
            searches.add(try keyword(text), at: base.addingTimeInterval(TimeInterval(offset)))
        }
        store.stored = searches
    }

    private func makeViewModel(now offset: TimeInterval = 1_000) -> SearchViewModel {
        let date = base.addingTimeInterval(offset)
        return SearchViewModel(store: store, searchService: service, now: { date })
    }

    private func texts(_ searches: RecentSearches) -> [String] {
        searches.items.map(\.keyword.text)
    }

    // MARK: 시작

    @Test("시작하면 저장된 최근 검색어를 읽고 최근 검색어 상태다")
    func loadsStoredSearches() throws {
        try seed(["swift", "rxswift"])
        let viewModel = makeViewModel()

        #expect(texts(viewModel.recentSearches) == ["swift", "rxswift"])
        #expect(viewModel.phase == .recent)
        #expect(viewModel.query.isEmpty)
    }

    @Test("저장된 데이터를 읽을 수 없으면 빈 목록으로 시작한다")
    func startsEmptyWhenCorrupted() {
        store.loadError = .corrupted
        let viewModel = makeViewModel()

        #expect(viewModel.recentSearches.items.isEmpty)
        #expect(viewModel.phase == .recent)
    }

    @Test("읽을 수 없는 데이터로 시작해도 검색하면 저장된다")
    func savesAfterCorruptedLoad() throws {
        store.loadError = .corrupted
        let viewModel = makeViewModel()

        viewModel.query = "swift"
        viewModel.submit()

        #expect(texts(store.stored) == ["swift"])
    }

    // MARK: 입력

    @Test("글자를 입력하면 입력 중 상태다")
    func typingPhase() {
        let viewModel = makeViewModel()
        viewModel.query = "sw"

        #expect(viewModel.phase == .typing)
        #expect(store.saveCount == 0)
    }

    @Test("공백뿐인 입력은 비어 있는 것으로 본다", arguments: ["", " ", "\n", " \t "])
    func blankQueryIsRecent(query: String) {
        let viewModel = makeViewModel()
        viewModel.query = query

        #expect(viewModel.phase == .recent)
    }

    // MARK: 제출

    @Test("제출하면 저장하고 결과 상태로 바뀐다")
    func submitSavesAndShowsResults() throws {
        try seed(["rxswift"])
        let viewModel = makeViewModel()

        viewModel.query = "swift"
        viewModel.submit()

        #expect(viewModel.phase == .results(try keyword("swift")))
        #expect(texts(viewModel.recentSearches) == ["swift", "rxswift"])
        #expect(viewModel.recentSearches.items.first?.searchedAt == base.addingTimeInterval(1_000))
        #expect(store.stored == viewModel.recentSearches)
        #expect(store.saveCount == 1)
    }

    @Test("제출하면 검색 바의 글자가 정리된 검색어로 바뀐다")
    func submitNormalizesQuery() throws {
        let viewModel = makeViewModel()

        viewModel.query = "  swift ui \n"
        viewModel.submit()

        #expect(viewModel.query == "swift ui")
        #expect(viewModel.phase == .results(try keyword("swift ui")))
    }

    @Test("공백뿐인 입력은 제출해도 검색하지 않고 저장하지 않는다", arguments: ["", "   ", "\n"])
    func blankSubmitDoesNothing(query: String) {
        let viewModel = makeViewModel()

        viewModel.query = query
        viewModel.submit()

        #expect(viewModel.phase == .recent)
        #expect(viewModel.recentSearches.items.isEmpty)
        #expect(store.saveCount == 0)
    }

    @Test("대소문자만 다른 검색어를 제출하면 하나로 합치고 새 표기를 쓴다")
    func submitMergesCaseVariants() throws {
        try seed(["swift", "rxswift"])
        let viewModel = makeViewModel()

        viewModel.query = "Swift"
        viewModel.submit()

        #expect(texts(viewModel.recentSearches) == ["Swift", "rxswift"])
    }

    @Test("저장에 실패해도 결과 상태로 바뀌고 목록은 메모리에 남는다")
    func submitSurvivesSaveFailure() throws {
        store.failsOnSave = true
        let viewModel = makeViewModel()

        viewModel.query = "swift"
        viewModel.submit()

        #expect(viewModel.phase == .results(try keyword("swift")))
        #expect(texts(viewModel.recentSearches) == ["swift"])
        #expect(store.stored.items.isEmpty)
    }

    // MARK: 결과 상태에서 벗어나기

    @Test("제출한 뒤 글자를 고치면 입력 중 상태로 돌아간다")
    func editingAfterSubmitLeavesResults() {
        let viewModel = makeViewModel()
        viewModel.query = "swift"
        viewModel.submit()

        viewModel.query = "swif"

        #expect(viewModel.phase == .typing)
    }

    @Test("고쳤다가 같은 글자로 되돌려도 다시 제출하기 전에는 결과 상태가 아니다")
    func retypingSameTextNeedsSubmit() {
        let viewModel = makeViewModel()
        viewModel.query = "swift"
        viewModel.submit()

        viewModel.query = "swif"
        viewModel.query = "swift"

        #expect(viewModel.phase == .typing)
    }

    @Test("제출한 뒤 글자를 모두 지우면 최근 검색어 상태로 돌아가고 방금 검색어가 맨 위다")
    func clearingAfterSubmitShowsRecent() throws {
        try seed(["rxswift"])
        let viewModel = makeViewModel()
        viewModel.query = "swift"
        viewModel.submit()

        viewModel.query = ""

        #expect(viewModel.phase == .recent)
        #expect(texts(viewModel.recentSearches) == ["swift", "rxswift"])
    }

    // MARK: 검색 실행

    @Test("제출하면 그 검색어의 첫 페이지를 요청한다")
    func submitStartsSearch() async throws {
        let viewModel = makeViewModel()

        viewModel.query = " swift "
        viewModel.submit()

        #expect(viewModel.results.state == .loading)
        await service.waitForRequests(1)
        #expect(await service.requests == [.init(keyword: try keyword("swift"), page: 1)])
    }

    @Test("최근 검색어를 누르면 그 검색어의 첫 페이지를 요청한다")
    func selectStartsSearch() async throws {
        try seed(["swift", "rxswift"])
        let viewModel = makeViewModel()

        viewModel.select(try #require(viewModel.recentSearches.items.last))

        #expect(viewModel.results.state == .loading)
        await service.waitForRequests(1)
        #expect(await service.requests == [.init(keyword: try keyword("rxswift"), page: 1)])
    }

    @Test("공백뿐인 입력은 제출해도 요청하지 않는다")
    func blankSubmitDoesNotSearch() async {
        let viewModel = makeViewModel()

        viewModel.query = "  "
        viewModel.submit()

        #expect(viewModel.results.state == .idle)
        #expect(await service.requests.isEmpty)
    }

    @Test("같은 검색어를 다시 제출하면 다시 요청한다")
    func resubmitSearchesAgain() async {
        let viewModel = makeViewModel()

        viewModel.query = "swift"
        viewModel.submit()
        await service.waitForRequests(1)
        viewModel.submit()
        await service.waitForRequests(2)

        #expect(await service.requests.count == 2)
    }

    @Test("제출한 뒤 글자를 고치면 검색을 그만둔다")
    func editingAfterSubmitCancelsSearch() {
        let viewModel = makeViewModel()
        viewModel.query = "swift"
        viewModel.submit()
        #expect(viewModel.results.state == .loading)

        viewModel.query = "swif"

        #expect(viewModel.results.state == .idle)
    }

    @Test("제출하면서 검색 바의 글자가 정리되어도 검색을 그만두지 않는다")
    func normalizingQueryKeepsSearch() {
        let viewModel = makeViewModel()

        viewModel.query = "  swift \n"
        viewModel.submit()

        #expect(viewModel.results.state == .loading)
    }

    // MARK: 최근 검색어 선택

    @Test("최근 검색어를 누르면 검색 바에 채우고 결과 상태로 바뀐다")
    func selectShowsResults() throws {
        try seed(["swift", "rxswift"])
        let viewModel = makeViewModel()

        viewModel.select(try #require(viewModel.recentSearches.items.last))

        #expect(viewModel.query == "rxswift")
        #expect(viewModel.phase == .results(try keyword("rxswift")))
    }

    @Test("최근 검색어를 누르면 검색 시각이 지금으로 바뀌어 맨 위로 온다")
    func selectRefreshesDate() throws {
        try seed(["swift", "rxswift"])
        let viewModel = makeViewModel()

        viewModel.select(try #require(viewModel.recentSearches.items.last))

        #expect(texts(viewModel.recentSearches) == ["rxswift", "swift"])
        #expect(viewModel.recentSearches.items.first?.searchedAt == base.addingTimeInterval(1_000))
        #expect(store.stored == viewModel.recentSearches)
    }

    // MARK: 자동완성

    @Test("입력 중이면 입력한 글자가 들어 있는 최근 검색어를 제안한다")
    func suggestsWhileTyping() throws {
        try seed(["RxSwift", "kotlin", "swift"])
        let viewModel = makeViewModel()

        viewModel.query = " SW "

        #expect(viewModel.phase == .typing)
        #expect(viewModel.suggestions.map(\.keyword.text) == ["RxSwift", "swift"])
    }

    @Test("검색어가 비어 있거나 공백뿐이면 제안이 없다", arguments: ["", "  "])
    func noSuggestionsWhenBlank(query: String) throws {
        try seed(["swift"])
        let viewModel = makeViewModel()

        viewModel.query = query

        #expect(viewModel.suggestions.isEmpty)
    }

    @Test("제출한 뒤에는 제안이 없고, 글자를 고치면 다시 나온다")
    func noSuggestionsAfterSubmit() throws {
        try seed(["swift"])
        let viewModel = makeViewModel()
        viewModel.query = "swi"

        viewModel.submit()
        #expect(viewModel.suggestions.isEmpty)

        viewModel.query = "sw"
        #expect(viewModel.suggestions.map(\.keyword.text) == ["swi", "swift"])
    }

    @Test("제안을 선택하면 그 검색어로 검색하고 검색 시각을 지금으로 바꾼다")
    func selectsSuggestion() throws {
        try seed(["kotlin", "RxSwift"])
        let viewModel = makeViewModel(now: 500)
        viewModel.query = "swift"
        let suggestion = try #require(viewModel.suggestions.first)

        viewModel.select(suggestion)

        let selected = try keyword("RxSwift")
        #expect(viewModel.phase == .results(selected))
        #expect(viewModel.query == "RxSwift")
        #expect(viewModel.suggestions.isEmpty)
        #expect(viewModel.recentSearches.items.first == RecentSearch(
            keyword: selected,
            searchedAt: base.addingTimeInterval(500)
        ))
        #expect(texts(store.stored) == ["RxSwift", "kotlin"])
    }

    // MARK: 삭제

    @Test("최근 검색어 하나를 지우면 그 항목만 빠지고 저장된다")
    func removeOne() throws {
        try seed(["swift", "rxswift", "tca"])
        let viewModel = makeViewModel()

        viewModel.remove(viewModel.recentSearches.items[1])

        #expect(texts(viewModel.recentSearches) == ["swift", "tca"])
        #expect(store.stored == viewModel.recentSearches)
        #expect(viewModel.phase == .recent)
    }

    @Test("전체삭제하면 목록이 비고 저장된다")
    func removeAll() throws {
        try seed(["swift", "rxswift", "tca"])
        let viewModel = makeViewModel()

        viewModel.removeAll()

        #expect(viewModel.recentSearches.items.isEmpty)
        #expect(store.stored.items.isEmpty)
        #expect(store.saveCount == 1)
    }

    @Test("삭제한 내용의 저장에 실패해도 화면의 목록에서는 빠진다")
    func removeSurvivesSaveFailure() throws {
        try seed(["swift", "rxswift"])
        store.failsOnSave = true
        let viewModel = makeViewModel()

        viewModel.remove(viewModel.recentSearches.items[0])

        #expect(texts(viewModel.recentSearches) == ["rxswift"])
        #expect(texts(store.stored) == ["swift", "rxswift"])
    }
}
