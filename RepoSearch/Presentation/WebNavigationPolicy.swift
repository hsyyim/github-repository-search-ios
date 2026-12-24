//
//  WebNavigationPolicy.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/25/26.
//

import Foundation

/// 웹 뷰가 링크를 따라갈지 정하는 규칙(D-69). `WKWebView`를 모르므로 웹 뷰 없이 테스트한다.
enum WebNavigationPolicy: Equatable {
    /// 그대로 이동한다.
    case allow
    /// 이동하지 않는다.
    case cancel
    /// 새 창을 만들지 않고 같은 웹 뷰에서 연다.
    case loadInSameView

    /// 이동이 향하는 곳.
    enum Target: Equatable {
        /// 주 프레임. 화면 전체가 바뀐다.
        case mainFrame
        /// 페이지 안의 프레임.
        case subframe
        /// 새 창(`target="_blank"` 등). 웹 뷰는 창을 만들어 주지 않으면 아무 일도 하지 않는다.
        case newWindow
    }

    static func decide(url: URL?, target: Target) -> WebNavigationPolicy {
        // 페이지 안의 프레임은 건드리지 않는다.
        if target == .subframe { return .allow }

        // 웹 주소가 아닌 링크(mailto 등)는 웹 뷰가 열지 못해 에러가 되므로 이동하지 않는다.
        guard let scheme = url?.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return .cancel
        }
        return target == .newWindow ? .loadInSameView : .allow
    }
}
