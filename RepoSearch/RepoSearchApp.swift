//
//  RepoSearchApp.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import SwiftUI

@main
struct RepoSearchApp: App {
    @State private var searchViewModel: SearchViewModel
    @State private var thumbnailLoader: ThumbnailLoader

    /// 의존성은 여기서 한 번 조립한다.
    init() {
        let searchService: any RepositorySearchService
        let thumbnailService: any ThumbnailService

        #if DEBUG
        // 실행 인자가 있으면 네트워크를 스텁으로 바꾼다. 화면 확인과 UI 테스트에 쓴다.
        let launch = LaunchConfiguration(defaults: .standard)
        if let scenario = launch.stub {
            searchService = StubRepositorySearchService(scenario: scenario)
            thumbnailService = StubThumbnailService()
        } else {
            searchService = GitHubRepositorySearchService(session: .shared)
            thumbnailService = GitHubThumbnailService(session: .shared)
        }
        if launch.resetsState {
            // 인자 자체는 저장되지 않으므로, 인자 없이 다시 띄우면 그 사이에 저장한 것이 남아 있다.
            UserDefaults.standard.removeObject(forKey: UserDefaultsRecentSearchStore.defaultKey)
        }
        #else
        searchService = GitHubRepositorySearchService(session: .shared)
        thumbnailService = GitHubThumbnailService(session: .shared)
        #endif

        let searchViewModel = SearchViewModel(
            store: UserDefaultsRecentSearchStore(defaults: .standard),
            searchService: searchService
        )
        #if DEBUG
        if let initialQuery = launch.initialQuery {
            searchViewModel.query = initialQuery
            searchViewModel.submit()
        } else if let initialText = launch.initialText {
            // 제출하지 않는다. 입력 중 화면(자동완성)을 조작 없이 띄우는 데 쓴다.
            searchViewModel.query = initialText
        }
        #endif
        _searchViewModel = State(initialValue: searchViewModel)
        _thumbnailLoader = State(initialValue: ThumbnailLoader(service: thumbnailService))
    }

    var body: some Scene {
        WindowGroup {
            SearchView(viewModel: searchViewModel, thumbnailLoader: thumbnailLoader)
        }
    }
}
