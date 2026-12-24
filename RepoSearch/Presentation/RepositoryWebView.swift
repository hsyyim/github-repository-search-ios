//
//  RepositoryWebView.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import SwiftUI
import WebKit

/// 저장소의 웹 페이지를 보여 주는 화면. 로딩 중에는 위쪽에 진행률 막대를, 첫 페이지가 실패하면 안내와 다시 시도를 보여 준다.
/// 페이지 안에서 옮겨 다닌 기록은 제목 줄 오른쪽의 버튼으로 오간다. 내비게이션의 뒤로 가기는 화면을 닫는다.
struct RepositoryWebView: View {
    @State private var viewModel: RepositoryWebViewModel

    init(repository: Repository) {
        _viewModel = State(initialValue: RepositoryWebViewModel(repository: repository))
    }

    var body: some View {
        ZStack {
            // 실패했을 때도 웹 뷰를 없애지 않는다. 없애면 다시 시도할 때 방문 기록을 잃는다.
            WebView(load: viewModel.load, historyMove: viewModel.historyMove, viewModel: viewModel)
                .ignoresSafeArea(edges: .bottom)
                .opacity(viewModel.state == .failed ? 0 : 1)

            if viewModel.state == .failed {
                failure
            }
        }
        // 진행률 막대는 페이지를 가리지 않으므로 완료될 때까지 둔다.
        .overlay(alignment: .top) {
            if viewModel.state == .loading {
                ProgressView(value: viewModel.progress)
                    .progressViewStyle(.linear)
                    .accessibilityLabel("페이지 불러오는 중")
            }
        }
        .overlay(alignment: .bottom) {
            if let notice = viewModel.notice {
                noticeBanner(notice)
            }
        }
        .animation(.default, value: viewModel.notice)
        .navigationTitle(viewModel.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("이전 페이지", systemImage: "chevron.backward") {
                    viewModel.goBack()
                }
                .disabled(!viewModel.canGoBack)

                Button("다음 페이지", systemImage: "chevron.forward") {
                    viewModel.goForward()
                }
                .disabled(!viewModel.canGoForward)
            }
        }
    }

    /// 읽던 페이지 위에 잠깐 떴다 사라지는 안내.
    private func noticeBanner(_ notice: RepositoryWebViewModel.Notice) -> some View {
        Text(notice.text)
            .font(.subheadline)
            .lineLimit(1)
            .dynamicTypeSize(...Self.noticeMaximumTypeSize)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .padding(.bottom, 24)
            .transition(.opacity)
            .accessibilityIdentifier("repositoryWeb.notice")
            .task(id: notice.number) {
                try? await Task.sleep(for: Self.noticeDuration)
                viewModel.dismissNotice(notice.number)
            }
    }

    private static let noticeDuration: Duration = .seconds(3)

    /// 안내의 글자 크기 상한. 더 커지면 두 줄이 되어 캡슐 모양의 배경이 덩어리처럼 보인다.
    private static let noticeMaximumTypeSize: DynamicTypeSize = .accessibility1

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

/// `WKWebView`를 감싼다(D-13). 페이지 이동의 시작, 진행률, 완료, 실패를 ViewModel에 알린다.
private struct WebView: UIViewRepresentable {
    /// 불러올 주소. 값이 바뀌면 SwiftUI가 `updateUIView`를 부른다.
    let load: RepositoryWebViewModel.Load
    /// 방문 기록에서 움직이라는 요청. 값이 바뀌면 SwiftUI가 `updateUIView`를 부른다.
    let historyMove: RepositoryWebViewModel.HistoryMove?
    let viewModel: RepositoryWebViewModel

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        context.coordinator.observe(webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // 다른 이유로 다시 불려도 같은 번호를 두 번 불러오지 않는다.
        if context.coordinator.loadedNumber != load.number {
            context.coordinator.loadedNumber = load.number
            webView.load(URLRequest(url: load.url))
        }
        if let historyMove, context.coordinator.movedNumber != historyMove.number {
            context.coordinator.movedNumber = historyMove.number
            switch historyMove.direction {
            case .back: webView.goBack()
            case .forward: webView.goForward()
            }
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loadedNumber: Int?
        var movedNumber: Int?
        private var observations: [NSKeyValueObservation] = []
        private let viewModel: RepositoryWebViewModel

        init(viewModel: RepositoryWebViewModel) {
            self.viewModel = viewModel
        }

        /// 진행률과 방문 기록의 변화를 ViewModel에 잇는다. 웹 뷰는 이 값들을 메인 스레드에서 바꾼다.
        func observe(_ webView: WKWebView) {
            let viewModel = viewModel
            let progress = webView.observe(\.estimatedProgress, options: [.new]) { _, change in
                guard let value = change.newValue else { return }
                MainActor.assumeIsolated {
                    viewModel.didChangeProgress(value)
                }
            }
            let history: @Sendable (WKWebView, NSKeyValueObservedChange<Bool>) -> Void = { webView, _ in
                MainActor.assumeIsolated {
                    viewModel.didChangeHistory(canGoBack: webView.canGoBack, canGoForward: webView.canGoForward)
                }
            }
            observations = [
                progress,
                webView.observe(\.canGoBack, options: [.new], changeHandler: history),
                webView.observe(\.canGoForward, options: [.new], changeHandler: history),
            ]
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            let target: WebNavigationPolicy.Target = switch navigationAction.targetFrame {
            case nil: .newWindow
            case let frame? where frame.isMainFrame: .mainFrame
            default: .subframe
            }
            switch WebNavigationPolicy.decide(url: navigationAction.request.url, target: target) {
            case .allow:
                return .allow
            case .cancel:
                return .cancel
            case .loadInSameView:
                webView.load(navigationAction.request)
                return .cancel
            }
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            viewModel.didCommit()
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            viewModel.didStart()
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
