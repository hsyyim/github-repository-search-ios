//
//  SearchViewModel.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation
import Observation
import os

/// 검색 화면의 상태. 검색어 입력, 제출, 최근 검색어 관리를 맡는다.
@MainActor
@Observable
final class SearchViewModel {
    enum Phase: Equatable {
        /// 검색어가 비어 있다. 최근 검색어를 보여 준다.
        case recent
        /// 입력 중이고 아직 제출하지 않았다.
        case typing
        /// 제출했다. 이 검색어의 결과를 보여 준다.
        case results(SearchKeyword)
    }

    /// 검색 바에 보이는 글자. 제출한 뒤에 글자가 바뀌면 결과 상태에서 벗어난다.
    var query = "" {
        didSet {
            if let submitted, query != submitted.text {
                self.submitted = nil
                results.cancel()
            }
        }
    }

    private(set) var recentSearches: RecentSearches

    /// 검색 결과의 상태. 제출하면 검색을 시작하고, 결과 상태에서 벗어나면 그만둔다.
    let results: SearchResultsViewModel

    var phase: Phase {
        if let submitted {
            return .results(submitted)
        }
        // 공백뿐인 입력은 검색어가 아니므로(D-43) 비어 있는 것으로 본다.
        return SearchKeyword(query) == nil ? .recent : .typing
    }

    /// 자동완성 제안. 입력 중일 때만 있고, 입력한 글자가 들어 있는 최근 검색어다.
    var suggestions: [RecentSearch] {
        guard submitted == nil, let keyword = SearchKeyword(query) else { return [] }
        return recentSearches.suggestions(matching: keyword)
    }

    private var submitted: SearchKeyword?
    private let store: any RecentSearchStore
    private let now: () -> Date

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "RepoSearch",
        category: "SearchViewModel"
    )

    init(
        store: any RecentSearchStore,
        searchService: any RepositorySearchService,
        now: @escaping () -> Date = Date.init
    ) {
        self.store = store
        results = SearchResultsViewModel(service: searchService)
        self.now = now
        do {
            recentSearches = try store.load()
        } catch {
            // 읽을 수 없는 데이터 때문에 검색이 막히면 안 된다(D-09). 상세 로그는 Store가 남긴다.
            recentSearches = RecentSearches()
        }
    }

    /// 지금 입력된 글자로 검색한다. 공백뿐이면 아무것도 하지 않는다.
    func submit() {
        guard let keyword = SearchKeyword(query) else { return }
        search(keyword)
    }

    /// 최근 검색어나 자동완성 제안을 눌러 검색한다. 검색 시각이 지금으로 바뀐다.
    func select(_ search: RecentSearch) {
        self.search(search.keyword)
    }

    func remove(_ search: RecentSearch) {
        recentSearches.remove(search.keyword)
        save()
    }

    func removeAll() {
        recentSearches.removeAll()
        save()
    }

    private func search(_ keyword: SearchKeyword) {
        recentSearches.add(keyword, at: now())
        save()
        // query의 didSet이 submitted를 지우지 않도록 먼저 넣는다.
        submitted = keyword
        query = keyword.text
        results.search(keyword)
    }

    /// 저장에 실패해도 화면은 메모리의 목록으로 계속 동작한다.
    private func save() {
        do {
            try store.save(recentSearches)
        } catch {
            Self.logger.error("최근 검색어 저장 실패: \(String(describing: error))")
        }
    }
}
