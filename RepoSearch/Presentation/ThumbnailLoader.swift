//
//  ThumbnailLoader.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import UIKit

/// 썸네일을 내려받아 미리 디코딩하고 메모리에 캐시한다.
///
/// 캐시가 디코딩한 이미지(`UIImage`)를 들기 때문에 Presentation에 둔다. 내려받기는 `ThumbnailService`가 한다.
@MainActor
final class ThumbnailLoader {
    /// 캐시에 두는 이미지 수의 상한. 120px 이미지는 디코딩하면 한 장에 약 58KB라 200장이 약 12MB다.
    /// `NSCache`의 상한은 엄격하지 않고, 메모리가 부족하면 시스템이 그 전에도 비운다.
    static let cacheCountLimit = 200

    /// 실패한 뒤 다시 시도하기 전에 기다리는 시간. 개수가 다시 시도하는 횟수다.
    static let defaultRetryDelays: [Duration] = [.seconds(1), .seconds(2)]

    private let service: any ThumbnailService
    private let retryDelays: [Duration]
    private let cache = NSCache<NSURL, UIImage>()

    init(service: any ThumbnailService, retryDelays: [Duration] = ThumbnailLoader.defaultRetryDelays) {
        self.service = service
        self.retryDelays = retryDelays
        cache.countLimit = Self.cacheCountLimit
    }

    /// 캐시에 있는 이미지. 없으면 `nil`이고 내려받지 않는다.
    func cachedImage(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    /// 캐시에 있으면 그것을, 없으면 내려받아 돌려준다.
    ///
    /// 내려받기에 실패하면 `retryDelays`만큼 기다리며 다시 시도한다. 행이 화면에 머무는 동안에는
    /// 이 호출이 다시 불리지 않으므로, 여기서 다시 시도하지 않으면 한 번의 실패가 그대로 남는다.
    /// 끝내 실패하거나 작업이 취소되면 `nil`이다. 그 결과는 캐시에 남기지 않으므로 다음에 부르면 다시 요청한다.
    /// 같은 주소를 동시에 불러도 요청을 합치지 않는다. 호출마다 취소가 독립이다.
    func image(for url: URL) async -> UIImage? {
        if let cached = cachedImage(for: url) {
            return cached
        }
        for attempt in 0...retryDelays.count {
            if attempt > 0 {
                try? await Task.sleep(for: retryDelays[attempt - 1])
            }
            if Task.isCancelled {
                return nil
            }
            do {
                let data = try await service.data(for: url)
                // 받은 데이터가 이미지가 아니면 다시 받아도 같으므로 다시 시도하지 않는다.
                guard let decoded = UIImage(data: data) else {
                    return nil
                }
                // `UIImage(data:)`는 디코딩을 처음 그릴 때로 미룬다. 그대로 두면 스크롤 중에 메인 스레드에서
                // 디코딩하므로, 여기서 미리 해 둔다(메인 밖에서 돈다). 실패하면 원래 이미지를 쓴다.
                let image = await decoded.byPreparingForDisplay() ?? decoded
                cache.setObject(image, forKey: url as NSURL)
                return image
            } catch is CancellationError {
                return nil
            } catch {
                continue
            }
        }
        return nil
    }
}
