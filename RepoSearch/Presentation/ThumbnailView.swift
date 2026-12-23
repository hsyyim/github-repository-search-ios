//
//  ThumbnailView.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import SwiftUI

/// 원형 썸네일. 불러오는 중이거나 실패하면 회색 원만 보인다.
struct ThumbnailView: View {
    let url: URL
    let loader: ThumbnailLoader

    @State private var loaded: UIImage?

    var body: some View {
        ZStack {
            Circle()
                .fill(.quaternary)

            // 스크롤로 다시 나타난 행은 상태가 비어 있다. 캐시를 바로 읽어 회색 원이 잠깐 보이는 것을 막는다.
            if let image = loaded ?? loader.cachedImage(for: url) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
        }
        .clipShape(Circle())
        // 행이 화면에서 사라지면 이 작업이 취소되고 내려받기도 취소된다.
        .task(id: url) {
            loaded = await loader.image(for: url)
        }
    }
}
