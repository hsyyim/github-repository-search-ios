//
//  WebNavigationPolicyTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/25/26.
//

import Foundation
import Testing
@testable import RepoSearch

@Suite("웹 뷰 이동 규칙")
struct WebNavigationPolicyTests {
    @Test("주 프레임의 웹 주소는 그대로 이동한다", arguments: ["https://github.com/apple/swift", "http://example.com", "HTTPS://GITHUB.COM"])
    func allowsWebAddressInMainFrame(address: String) {
        #expect(WebNavigationPolicy.decide(url: URL(string: address), target: .mainFrame) == .allow)
    }

    @Test(
        "웹 주소가 아닌 링크는 주 프레임에서도 새 창에서도 이동하지 않는다",
        arguments: ["mailto:someone@example.com", "tel:0000", "itms-apps://apps.apple.com/app/id1", "x-github-client://openRepo"],
        [WebNavigationPolicy.Target.mainFrame, .newWindow]
    )
    func cancelsNonWebAddress(address: String, target: WebNavigationPolicy.Target) {
        #expect(WebNavigationPolicy.decide(url: URL(string: address), target: target) == .cancel)
    }

    @Test("주소가 없으면 이동하지 않는다")
    func cancelsMissingAddress() {
        #expect(WebNavigationPolicy.decide(url: nil, target: .mainFrame) == .cancel)
    }

    @Test("새 창으로 여는 웹 주소는 같은 웹 뷰에서 연다")
    func loadsNewWindowLinkInSameView() {
        let url = URL(string: "https://docs.github.com")
        #expect(WebNavigationPolicy.decide(url: url, target: .newWindow) == .loadInSameView)
    }

    @Test("페이지 안의 프레임은 주소와 무관하게 건드리지 않는다", arguments: ["https://example.com/embed", "about:blank", "data:text/html,x"])
    func allowsSubframe(address: String) {
        #expect(WebNavigationPolicy.decide(url: URL(string: address), target: .subframe) == .allow)
    }
}
