//
//  RepositoryWebView.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import SwiftUI
import WebKit

/// 저장소의 웹 페이지를 보여 주는 화면. 로딩 중에는 진행 표시를, 실패하면 안내와 다시 시도를 보여 준다.
struct RepositoryWebView: View {
    @State private var viewModel: RepositoryWebViewModel

    init(repository: Repository) {
        _viewModel = State(initialValue: RepositoryWebViewModel(repository: repository))
    }

    var body: some View {
        ZStack {
            // 실패했을 때도 웹 뷰를 없애지 않는다. 없애면 다시 시도할 때 방문 기록과 쿠키를 잃는다.
            WebView(load: viewModel.load, viewModel: viewModel)
                .ignoresSafeArea(edges: .bottom)
                .opacity(viewModel.state == .failed ? 0 : 1)

            switch viewModel.state {
            case .loading:
                ProgressView()
            case .loaded:
                EmptyView()
            case .failed:
                failure
            }
        }
        .navigationTitle(viewModel.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var failure: some View {
        VStack(spacing: 16) {
            Text("페이지를 불러오지 못했습니다")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("다시 시도") {
                viewModel.retry()
            }
            .buttonStyle(.bordered)
        }
        .padding()
    }
}

/// `WKWebView`를 감싼다(D-13). 페이지 이동의 시작, 내용 도착, 완료, 실패를 ViewModel에 알린다.
private struct WebView: UIViewRepresentable {
    /// 불러올 주소. 값이 바뀌면 SwiftUI가 `updateUIView`를 부른다.
    let load: RepositoryWebViewModel.Load
    let viewModel: RepositoryWebViewModel

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // 다른 이유로 다시 불려도 같은 번호를 두 번 불러오지 않는다.
        guard context.coordinator.loadedNumber != load.number else { return }
        context.coordinator.loadedNumber = load.number
        webView.load(URLRequest(url: load.url))
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loadedNumber: Int?
        private let viewModel: RepositoryWebViewModel

        init(viewModel: RepositoryWebViewModel) {
            self.viewModel = viewModel
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            // 페이지 안의 프레임은 건드리지 않는다.
            if let frame = navigationAction.targetFrame, !frame.isMainFrame { return .allow }

            // 웹 주소가 아닌 링크(mailto 등)는 웹 뷰가 열지 못해 에러가 되므로 이동하지 않는다.
            guard let scheme = navigationAction.request.url?.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else { return .cancel }

            // 새 창으로 여는 링크는 창을 만들지 않으면 아무 일도 없다. 같은 웹 뷰에서 연다.
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
                return .cancel
            }
            return .allow
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            viewModel.didStart()
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            viewModel.didCommit()
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            viewModel.didFinish()
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: any Error
        ) {
            viewModel.didFail(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            viewModel.didFail(error)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            viewModel.didTerminate(at: webView.url)
        }
    }
}
