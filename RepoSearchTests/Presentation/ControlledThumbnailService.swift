//
//  ControlledThumbnailService.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
@testable import RepoSearch

/// 테스트가 응답 시점을 정하는 썸네일 Service.
///
/// 요청은 `respond(to:with:)`를 부를 때까지 끝나지 않는다. 작업이 취소되면 `URLSession`처럼
/// `CancellationError`로 끝내고, 취소된 요청의 번호를 `cancelled`에 남긴다.
actor ControlledThumbnailService: ThumbnailService {
    private(set) var requests: [URL] = []
    private(set) var cancelled: [Int] = []

    private var pending: [Int: CheckedContinuation<Data, any Error>] = [:]
    private var waiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    func data(for url: URL) async throws -> Data {
        let index = requests.count
        requests.append(url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled {
                    cancelled.append(index)
                    continuation.resume(throwing: CancellationError())
                } else {
                    pending[index] = continuation
                }
                resumeWaiters()
            }
        } onCancel: {
            Task { await self.cancel(index) }
        }
    }

    /// 요청이 `count`개 들어올 때까지 기다린다.
    func waitForRequests(_ count: Int) async {
        guard requests.count < count else { return }
        await withCheckedContinuation { continuation in
            waiters.append((count, continuation))
        }
    }

    /// `index`번째(0부터) 요청에 답한다.
    func respond(to index: Int, with result: Result<Data, any Error>) {
        pending.removeValue(forKey: index)?.resume(with: result)
    }

    private func cancel(_ index: Int) {
        guard let continuation = pending.removeValue(forKey: index) else { return }
        cancelled.append(index)
        continuation.resume(throwing: CancellationError())
    }

    private func resumeWaiters() {
        let ready = waiters.filter { $0.count <= requests.count }
        waiters.removeAll { $0.count <= requests.count }
        for waiter in ready {
            waiter.continuation.resume()
        }
    }
}
