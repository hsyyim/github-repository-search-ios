//
//  RepositoryWebViewModel.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
import Observation

/// 저장소 웹 페이지 화면의 상태. 웹 뷰가 알려 주는 이벤트를 받아 로딩, 완료, 실패를 정한다.
/// 웹 뷰를 모르므로 웹 뷰 없이 테스트한다.
@MainActor
@Observable
final class RepositoryWebViewModel {
    enum State: Equatable {
        case loading
        case loaded
        case failed
    }

    /// 웹 뷰가 불러와야 하는 주소. 번호가 바뀌면 웹 뷰가 다시 불러온다.
    struct Load: Equatable {
        let number: Int
        let url: URL
    }

    let title: String
    private(set) var state: State = .loading
    /// 로딩 중인 페이지의 진행률(0 ~ 1). 로딩 상태일 때만 화면에 쓴다.
    private(set) var progress: Double = 0
    private(set) var load: Load

    private let repositoryURL: URL
    /// 실패한 주소. 다시 시도할 때 저장소 첫 페이지가 아니라 실패한 그 페이지를 불러온다.
    @ObservationIgnored private var failedURL: URL?

    init(repository: Repository) {
        title = repository.name
        repositoryURL = repository.htmlURL
        load = Load(number: 0, url: repository.htmlURL)
    }

    /// 페이지 이동이 시작됐다. 페이지 안의 링크로 이동할 때도 불린다.
    func didStart() {
        // 진행률은 건드리지 않는다. 웹 뷰가 이 알림보다 먼저 새 이동의 진행률을 알려 준다.
        state = .loading
    }

    /// 웹 뷰가 추정한 진행률이 바뀌었다.
    func didChangeProgress(_ value: Double) {
        progress = min(max(value, 0), 1)
    }

    func didFinish() {
        state = .loaded
    }

    /// 페이지 이동이 실패했다. 취소는 실패가 아니다.
    /// 새 이동이 이전 이동을 밀어내면 이전 이동이 취소로 끝나고, 결과는 새 이동이 알려 준다.
    func didFail(_ error: any Error) {
        let error = error as NSError
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return }
        failedURL = error.userInfo[NSURLErrorFailingURLErrorKey] as? URL
        state = .failed
    }

    /// 웹 콘텐츠 프로세스가 죽어 화면이 비었다.
    /// - Parameter url: 그때 보고 있던 주소.
    func didTerminate(at url: URL?) {
        failedURL = url
        state = .failed
    }

    /// 실패한 페이지를 다시 불러온다. 실패 상태가 아니면 아무것도 하지 않는다.
    func retry() {
        guard state == .failed else { return }
        load = Load(number: load.number + 1, url: failedURL ?? repositoryURL)
        failedURL = nil
        progress = 0
        state = .loading
    }
}
