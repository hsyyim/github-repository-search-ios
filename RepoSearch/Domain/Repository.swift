//
//  Repository.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation

/// GitHub 저장소. 검색 결과의 한 항목이다.
struct Repository: Identifiable, Equatable, Sendable {
    /// GitHub이 매긴 저장소 번호. 이름은 소유자가 다르면 겹치므로 식별에 쓰지 않는다.
    let id: Int
    let name: String
    let ownerLogin: String
    let avatarURL: URL
    /// 저장소의 웹 페이지 주소.
    let htmlURL: URL
}

/// 검색 결과의 한 페이지.
struct RepositorySearchPage: Equatable, Sendable {
    /// 검색어에 맞는 저장소의 전체 수. API가 실제로 내주는 건수와 다르다.
    /// 화면 표시에만 쓰고, 다음 페이지가 있는지는 이 값으로 판단하지 않는다.
    let totalCount: Int
    let repositories: [Repository]
}
