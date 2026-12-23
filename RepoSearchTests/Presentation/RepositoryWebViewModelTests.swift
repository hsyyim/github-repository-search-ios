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

    @Test("진행률이 올라도 완료 전에는 로딩이다. 완료 뒤에 실패해도 실패다")
    func loadingUntilFinished() {
        let viewModel = makeViewModel()
        viewModel.didStart()
        viewModel.didChangeProgress(0.9)
        #expect(viewModel.state == .loading)

        viewModel.didFinish()
        viewModel.didFail(urlError(NSURLErrorNetworkConnectionLost))
        #expect(viewModel.state == .failed)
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

    @Test("이동이 실패하면 실패다")
    func fails() {
        let viewModel = makeViewModel()
        viewModel.didStart()

        viewModel.didFail(urlError(NSURLErrorNotConnectedToInternet))

        #expect(viewModel.state == .failed)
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

    @Test("다른 페이지로 가다 실패했으면 다시 시도는 그 페이지를 불러온다")
    func retryLoadsFailedPage() {
        let viewModel = makeViewModel()
        viewModel.didStart()
        viewModel.didFinish()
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
}
