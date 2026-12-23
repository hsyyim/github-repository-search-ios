//
//  StubThumbnailService.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

#if DEBUG
import UIKit

/// 네트워크 없이 단색 이미지를 돌려주는 썸네일 Service. 디버그 빌드에만 있다.
///
/// 색은 주소의 마지막 숫자로 정해서 행마다 다르고 실행마다 같다.
struct StubThumbnailService: ThumbnailService {
    func data(for url: URL) async throws -> Data {
        try Task.checkCancellation()
        let number = Int(url.lastPathComponent) ?? 0
        let color = UIColor(
            hue: CGFloat(number * 37 % 360) / 360,
            saturation: 0.55,
            brightness: 0.85,
            alpha: 1
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 8, height: 8)
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }
}
#endif
