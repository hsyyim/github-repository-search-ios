//
//  ThumbnailLoaderTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/23/26.
//

import Testing
import UIKit
@testable import RepoSearch

// 요청을 기다리는 도우미에는 제한 시간이 없다. 회귀가 나면 멈추지 않고 실패하게 한다.
@Suite("썸네일 로더", .timeLimit(.minutes(1)))
@MainActor
struct ThumbnailLoaderTests {
    private let service = ControlledThumbnailService()
    private let loader: ThumbnailLoader

    private let url = URL(string: "https://example.com/avatar/1")!
    private let otherURL = URL(string: "https://example.com/avatar/2")!

    /// 기본 로더는 다시 시도하지 않는다. 다시 시도는 `retryingLoader()`로 따로 확인한다.
    init() {
        loader = ThumbnailLoader(service: service, retryDelays: [])
    }

    /// 기다리지 않고 두 번까지 다시 시도하는 로더.
    private func retryingLoader() -> ThumbnailLoader {
        ThumbnailLoader(service: service, retryDelays: [.zero, .zero])
    }

    /// 디코딩되는 작은 PNG.
    private static let png: Data = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2))
        .pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }

    /// `index`번째 요청이 들어오면 `result`로 답하고, 로더가 돌려준 이미지를 받는다.
    private func load(
        _ url: URL, request index: Int, respond result: Result<Data, any Error>
    ) async -> UIImage? {
        let loader = loader
        let task = Task { await loader.image(for: url) }
        await service.waitForRequests(index + 1)
        await service.respond(to: index, with: result)
        return await task.value
    }

    @Test("내려받은 이미지를 돌려주고 캐시에 둔다")
    func loadsAndCaches() async {
        #expect(loader.cachedImage(for: url) == nil)

        let image = await load(url, request: 0, respond: .success(Self.png))

        #expect(image != nil)
        #expect(loader.cachedImage(for: url) === image)
        #expect(await service.requests == [url])
    }

    @Test("캐시에 있으면 다시 요청하지 않는다")
    func cacheHitSkipsRequest() async {
        let first = await load(url, request: 0, respond: .success(Self.png))

        let second = await loader.image(for: url)

        #expect(second != nil)
        #expect(second === first)
        #expect(await service.requests.count == 1)
    }

    @Test("주소가 다르면 따로 요청한다")
    func differentURLsLoadSeparately() async {
        _ = await load(url, request: 0, respond: .success(Self.png))
        _ = await load(otherURL, request: 1, respond: .success(Self.png))

        #expect(await service.requests == [url, otherURL])
    }

    @Test("작업을 취소하면 내려받기가 취소되고 캐시에 남지 않는다")
    func cancellationCancelsRequest() async {
        let loader = loader
        let url = url
        let task = Task { await loader.image(for: url) }
        await service.waitForRequests(1)

        task.cancel()

        #expect(await task.value == nil)
        #expect(await service.cancelled == [0])
        #expect(loader.cachedImage(for: url) == nil)
    }

    @Test("취소된 뒤 다시 부르면 다시 요청한다")
    func reloadsAfterCancellation() async {
        let loader = loader
        let url = url
        let task = Task { await loader.image(for: url) }
        await service.waitForRequests(1)
        task.cancel()
        _ = await task.value

        let image = await load(url, request: 1, respond: .success(Self.png))

        #expect(image != nil)
        #expect(await service.requests.count == 2)
    }

    @Test("실패하면 이미지가 없고, 다음에 부르면 다시 요청한다")
    func failureIsNotCached() async {
        let failed = await load(url, request: 0, respond: .failure(ThumbnailError.network))
        #expect(failed == nil)
        #expect(loader.cachedImage(for: url) == nil)

        let image = await load(url, request: 1, respond: .success(Self.png))

        #expect(image != nil)
        #expect(await service.requests.count == 2)
    }

    @Test("이미지로 읽을 수 없는 데이터는 실패로 본다")
    func undecodableDataFails() async {
        let image = await load(url, request: 0, respond: .success(Data("not an image".utf8)))

        #expect(image == nil)
        #expect(loader.cachedImage(for: url) == nil)
    }

    // MARK: 다시 시도

    @Test("실패하면 다시 시도하고, 성공하면 그 이미지를 돌려주고 캐시에 둔다")
    func retriesAfterFailure() async {
        let loader = retryingLoader()
        let url = url
        let task = Task { await loader.image(for: url) }

        await service.waitForRequests(1)
        await service.respond(to: 0, with: .failure(ThumbnailError.network))
        await service.waitForRequests(2)
        await service.respond(to: 1, with: .success(Self.png))

        let image = await task.value
        #expect(image != nil)
        #expect(loader.cachedImage(for: url) === image)
        #expect(await service.requests == [url, url])
    }

    @Test("정해 둔 횟수만큼 다시 시도해도 실패하면 이미지가 없다")
    func givesUpAfterRetries() async {
        let loader = retryingLoader()
        let url = url
        let task = Task { await loader.image(for: url) }

        for index in 0..<3 {
            await service.waitForRequests(index + 1)
            await service.respond(to: index, with: .failure(ThumbnailError.badResponse))
        }

        #expect(await task.value == nil)
        #expect(await service.requests.count == 3)
        #expect(loader.cachedImage(for: url) == nil)
    }

    @Test("취소된 요청은 다시 시도하지 않는다")
    func doesNotRetryAfterCancellation() async {
        let loader = retryingLoader()
        let url = url
        let task = Task { await loader.image(for: url) }
        await service.waitForRequests(1)

        task.cancel()

        #expect(await task.value == nil)
        #expect(await service.requests.count == 1)
    }

    @Test("이미지로 읽을 수 없는 데이터는 다시 시도하지 않는다")
    func doesNotRetryUndecodableData() async {
        let loader = retryingLoader()
        let url = url
        let task = Task { await loader.image(for: url) }
        await service.waitForRequests(1)
        await service.respond(to: 0, with: .success(Data("not an image".utf8)))

        #expect(await task.value == nil)
        #expect(await service.requests.count == 1)
    }
}
