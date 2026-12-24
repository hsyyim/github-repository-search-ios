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

    /// 방문 기록에서 움직이라는 요청. 번호가 바뀌면 웹 뷰가 움직인다.
    struct HistoryMove: Equatable {
        enum Direction: Equatable {
            case back
            case forward
        }

        let number: Int
        let direction: Direction
    }

    /// 읽던 페이지를 둔 채 잠깐 보여 주는 안내. 번호는 안내마다 다르다.
    struct Notice: Equatable {
        let number: Int
        let text: String
    }

    static let navigationFailureText = "페이지를 열지 못했습니다"

    let title: String
    private(set) var state: State = .loading
    /// 로딩 중인 페이지의 진행률(0 ~ 1). 로딩 상태일 때만 화면에 쓴다.
    private(set) var progress: Double = 0
    private(set) var load: Load
    private(set) var historyMove: HistoryMove?
    /// 페이지 안의 방문 기록에서 뒤로, 앞으로 갈 곳이 있는지. 웹 뷰가 알려 준다.
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    private(set) var notice: Notice?

    /// 화면에 페이지가 한 번이라도 떴는지. 뜬 뒤의 이동 실패는 읽던 페이지를 가리지 않는다.
    @ObservationIgnored private var hasDisplayedPage = false
    @ObservationIgnored private var noticeNumber = 0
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

    /// 새 페이지의 내용이 도착해 화면에 그려지기 시작했다.
    func didCommit() {
        hasDisplayedPage = true
    }

    /// 방문 기록에서 갈 수 있는 곳이 바뀌었다.
    func didChangeHistory(canGoBack: Bool, canGoForward: Bool) {
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
    }

    /// 이전 페이지로 간다. 갈 곳이 없으면 아무것도 하지 않는다.
    func goBack() {
        guard canGoBack else { return }
        move(.back)
    }

    /// 다음 페이지로 간다. 갈 곳이 없으면 아무것도 하지 않는다.
    func goForward() {
        guard canGoForward else { return }
        move(.forward)
    }

    private func move(_ direction: HistoryMove.Direction) {
        historyMove = HistoryMove(number: (historyMove?.number ?? 0) + 1, direction: direction)
    }

    /// 안내를 지운다. 그 사이에 새 안내가 떴으면 지우지 않는다.
    func dismissNotice(_ number: Int) {
        guard notice?.number == number else { return }
        notice = nil
    }

    func didFinish() {
        hasDisplayedPage = true
        state = .loaded
    }

    /// 페이지 이동이 실패했다. 취소는 실패가 아니다.
    /// 새 이동이 이전 이동을 밀어내면 이전 이동이 취소로 끝나고, 결과는 새 이동이 알려 준다.
    ///
    /// 아직 아무 페이지도 뜨지 않았으면 실패 화면이 된다. 페이지가 뜬 뒤라면(페이지 안의 링크가 실패)
    /// 읽던 페이지를 두고 안내만 잠깐 보여 준다.
    func didFail(_ error: any Error) {
        let error = error as NSError
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return }
        guard !hasDisplayedPage else {
            // 읽던 페이지가 있다. 실패 화면으로 가리면 돌아갈 길이 없으므로 페이지를 두고 안내만 한다.
            noticeNumber += 1
            notice = Notice(number: noticeNumber, text: Self.navigationFailureText)
            state = .loaded
            return
        }
        failedURL = error.userInfo[NSURLErrorFailingURLErrorKey] as? URL
        state = .failed
    }

    /// 웹 콘텐츠 프로세스가 죽어 화면이 비었다.
    /// - Parameter url: 그때 보고 있던 주소.
    func didTerminate(at url: URL?) {
        // 화면이 비었으므로 다음 실패는 다시 실패 화면으로 간다.
        hasDisplayedPage = false
        notice = nil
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
