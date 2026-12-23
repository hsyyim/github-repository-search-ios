//
//  RepoSearchApp.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import SwiftUI

@main
struct RepoSearchApp: App {
    /// 의존성은 여기서 한 번 조립한다.
    @State private var searchViewModel = SearchViewModel(
        store: UserDefaultsRecentSearchStore(defaults: .standard),
        searchService: GitHubRepositorySearchService(session: .shared)
    )
    @State private var thumbnailLoader = ThumbnailLoader(
        service: GitHubThumbnailService(session: .shared)
    )

    var body: some Scene {
        WindowGroup {
            SearchView(viewModel: searchViewModel, thumbnailLoader: thumbnailLoader)
        }
    }
}
