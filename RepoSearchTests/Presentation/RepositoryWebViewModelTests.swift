//
//  RepositoryWebViewModelTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
import Testing
@testable import RepoSearch

@MainActor
@Suite("저장소 웹 페이지 ViewModel")
struct RepositoryWebViewModelTests {
    private let repositoryURL = URL(string: "https://github.com/apple/swift")!
    private let issuesURL = URL(string: "https://github.com/apple/swift/issues")!

    private func makeViewModel() -> RepositoryWebViewModel {
        RepositoryWebViewModel(
            repository: Repository(
                id: 1,
                name: "swift",
                ownerLogin: "apple",
                avatarURL: URL(string: "https://avatars.example.com/u/1")!,
                htmlURL: repositoryURL
            )
        )
    }

    private func urlError(_ code: Int, failingURL: URL? = nil) -> NSError {
        var userInfo: [String: Any] = [:]
        userInfo[NSURLErrorFailingURLErrorKey] = failingURL
        return NSError(domain: NSURLErrorDomain, code: code, userInfo: userInfo)
    }

    @Test("처음에는 로딩이고 저장소의 웹 주소를 불러온다. 제목은 저장소 이름이다")
    func startsLoadingRepositoryPage() {
        let viewModel = makeViewModel()

        #expect(viewModel.state == .loading)
        #expect(viewModel.progress == 0)
        #expect(viewModel.load == .init(number: 0, url: repositoryURL))
        #expect(viewModel.title == "swift")
    }

    @Test("진행률을 받아 두고, 0과 1 사이로 맞춘다", arguments: [(0.4, 0.4), (-0.5, 0.0), (1.5, 1.0)])
    func progress(value: Double, expected: Double) {
        let viewModel = makeViewModel()
        viewModel.didStart()

        viewModel.didChangeProgress(value)

        #expect(viewModel.progress == expected)
        #expect(viewModel.state == .loading)
    }

    @Test("진행률이 올라도 완료 전에는 로딩이다")
    func loadingUntilFinished() {
        let viewModel = makeViewModel()
        viewModel.didStart()
        viewModel.didChangeProgress(0.9)
        #expect(viewModel.state == .loading)

        viewModel.didFinish()
        #expect(viewModel.state == .loaded)
    }

    @Test("이동 시작 알림은 먼저 받은 진행률을 지우지 않는다")
    func startKeepsProgress() {
        let viewModel = makeViewModel()

        viewModel.didChangeProgress(0.1)
        viewModel.didStart()

        #expect(viewModel.progress == 0.1)
    }

    @Test("다시 시도는 진행률을 0부터 다시 시작한다")
    func retryResetsProgress() {
        let viewModel = makeViewModel()
        viewModel.didStart()
        viewModel.didChangeProgress(0.5)
        viewModel.didFail(urlError(NSURLErrorTimedOut))

        viewModel.retry()

        #expect(viewModel.progress == 0)
    }

    @Test("페이지를 다 불러오면 완료다")
    func finishes() {
        let viewModel = makeViewModel()

        viewModel.didStart()
        viewModel.didFinish()

        #expect(viewModel.state == .loaded)
    }

    @Test("페이지 안에서 다른 페이지로 이동하면 다시 로딩이다")
    func loadingAgainOnNavigation() {
        let viewModel = makeViewModel()
        viewModel.didStart()
        viewModel.didFinish()

        viewModel.didStart()

        #expect(viewModel.state == .loading)
    }

    @Test("첫 페이지가 뜨기 전에 실패하면 실패 화면이다. 안내는 띄우지 않는다")
    func fails() {
        let viewModel = makeViewModel()
        viewModel.didStart()

        viewModel.didFail(urlError(NSURLErrorNotConnectedToInternet))

        #expect(viewModel.state == .failed)
        #expect(viewModel.notice == nil)
    }

    @Test("페이지가 뜬 뒤의 이동 실패는 읽던 페이지를 두고 안내만 띄운다")
    func failureAfterDisplayKeepsPage() {
        let viewModel = makeViewModel()
        viewModel.didStart()
        viewModel.didFinish()
        viewModel.didStart()

        viewModel.didFail(urlError(NSURLErrorCannotFindHost, failingURL: issuesURL))

        #expect(viewModel.state == .loaded)
        #expect(viewModel.notice == .init(number: 1, text: "페이지를 열지 못했습니다"))
        // 실패 화면이 아니므로 다시 시도는 아무것도 하지 않는다.
        viewModel.retry()
        #expect(viewModel.load.number == 0)
    }

    @Test("내용이 도착한 페이지는 완료 전이라도 뜬 것으로 본다")
    func commitCountsAsDisplayed() {
        let viewModel = makeViewModel()
        viewModel.didStart()
        viewModel.didCommit()

        viewModel.didFail(urlError(NSURLErrorNetworkConnectionLost))

        #expect(viewModel.state == .loaded)
        #expect(viewModel.notice != nil)
    }

    @Test("안내는 자기 번호로만 지워진다. 그 사이에 뜬 새 안내는 남는다")
    func dismissesOnlyMatchingNotice() {
        let viewModel = makeViewModel()
        viewModel.didFinish()
        viewModel.didFail(urlError(NSURLErrorTimedOut))
        viewModel.didFail(urlError(NSURLErrorTimedOut))
        #expect(viewModel.notice?.number == 2)

        viewModel.dismissNotice(1)
        #expect(viewModel.notice?.number == 2)

        viewModel.dismissNotice(2)
        #expect(viewModel.notice == nil)
    }

    @Test("뜬 뒤의 취소는 안내도 띄우지 않는다")
    func cancellationAfterDisplayShowsNothing() {
        let viewModel = makeViewModel()
        viewModel.didFinish()
        viewModel.didStart()

        viewModel.didFail(urlError(NSURLErrorCancelled))

        #expect(viewModel.state == .loading)
        #expect(viewModel.notice == nil)
    }

    @Test("방문 기록에 갈 곳이 있을 때만 뒤로, 앞으로 요청을 낸다")
    func historyMoves() {
        let viewModel = makeViewModel()
        #expect(!viewModel.canGoBack)
        #expect(!viewModel.canGoForward)

        viewModel.goBack()
        viewModel.goForward()
        #expect(viewModel.historyMove == nil)

        viewModel.didChangeHistory(canGoBack: true, canGoForward: false)
        viewModel.goForward()
        #expect(viewModel.historyMove == nil)
        viewModel.goBack()
        #expect(viewModel.historyMove == .init(number: 1, direction: .back))

        viewModel.didChangeHistory(canGoBack: false, canGoForward: true)
        viewModel.goForward()
        #expect(viewModel.historyMove == .init(number: 2, direction: .forward))
    }

    @Test("같은 방향으로 두 번 가면 번호가 달라 웹 뷰가 두 번 움직인다")
    func repeatedMoveChangesNumber() {
        let viewModel = makeViewModel()
        viewModel.didChangeHistory(canGoBack: true, canGoForward: false)

        viewModel.goBack()
        viewModel.goBack()

        #expect(viewModel.historyMove == .init(number: 2, direction: .back))
    }

    @Test("취소는 실패로 보지 않는다")
    func ignoresCancellation() {
        let viewModel = makeViewModel()
        viewModel.didStart()

        viewModel.didFail(urlError(NSURLErrorCancelled))

        #expect(viewModel.state == .loading)
    }

    @Test("다시 시도하면 로딩으로 돌아가고 번호를 올려 같은 주소를 다시 불러온다")
    func retryReloads() {
        let viewModel = makeViewModel()
        viewModel.didStart()
        viewModel.didFail(urlError(NSURLErrorTimedOut, failingURL: repositoryURL))

        viewModel.retry()

        #expect(viewModel.state == .loading)
        #expect(viewModel.load == .init(number: 1, url: repositoryURL))
    }

    @Test("첫 페이지가 다른 주소로 넘겨지다 실패했으면 다시 시도는 실패한 그 주소를 불러온다")
    func retryLoadsFailedPage() {
        let viewModel = makeViewModel()
        viewModel.didStart()
        viewModel.didFail(urlError(NSURLErrorTimedOut, failingURL: issuesURL))

        viewModel.retry()

        #expect(viewModel.load == .init(number: 1, url: issuesURL))
    }

    @Test("실패한 주소를 모르면 저장소 주소로 다시 시도한다")
    func retryFallsBackToRepositoryPage() {
        let viewModel = makeViewModel()
        viewModel.didStart()
        viewModel.didFail(urlError(NSURLErrorTimedOut))

        viewModel.retry()

        #expect(viewModel.load == .init(number: 1, url: repositoryURL))
    }

    @Test("이전 실패의 주소가 다음 다시 시도에 남지 않는다")
    func failedURLDoesNotLeakIntoNextRetry() {
        let viewModel = makeViewModel()
        viewModel.didFail(urlError(NSURLErrorTimedOut, failingURL: issuesURL))
        viewModel.retry()
        viewModel.didFail(urlError(NSURLErrorTimedOut))

        viewModel.retry()

        #expect(viewModel.load == .init(number: 2, url: repositoryURL))
    }

    @Test("실패가 아니면 다시 시도는 아무것도 하지 않는다")
    func retryOnlyWhenFailed() {
        let viewModel = makeViewModel()

        viewModel.retry()
        #expect(viewModel.load.number == 0)

        viewModel.didFinish()
        viewModel.retry()
        #expect(viewModel.load.number == 0)
        #expect(viewModel.state == .loaded)
    }

    @Test("웹 콘텐츠 프로세스가 죽으면 실패이고, 다시 시도는 보고 있던 페이지를 불러온다")
    func processTermination() {
        let viewModel = makeViewModel()
        viewModel.didStart()
        viewModel.didFinish()

        viewModel.didTerminate(at: issuesURL)
        #expect(viewModel.state == .failed)

        viewModel.retry()
        #expect(viewModel.load == .init(number: 1, url: issuesURL))
    }

    @Test("프로세스가 죽은 뒤에는 화면이 비었으므로 다음 실패는 다시 실패 화면이다")
    func failureAfterTerminationShowsFailureScreen() {
        let viewModel = makeViewModel()
        viewModel.didFinish()
        viewModel.didTerminate(at: issuesURL)
        viewModel.retry()

        viewModel.didFail(urlError(NSURLErrorTimedOut, failingURL: issuesURL))

        #expect(viewModel.state == .failed)
        #expect(viewModel.notice == nil)
    }
}
