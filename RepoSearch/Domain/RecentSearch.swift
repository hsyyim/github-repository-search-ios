//
//  RecentSearch.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation

/// 최근 검색어 한 건.
struct RecentSearch: Equatable, Sendable {
    let keyword: SearchKeyword
    let searchedAt: Date
}
