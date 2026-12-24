//
//  SearchResultsView.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import SwiftUI

/// 검색 결과. 로딩, 목록, 0건, 에러 중 하나를 보여 준다. 목록은 내려가면 다음 페이지가 이어 붙는다.
struct SearchResultsView: View {
    let viewModel: SearchResultsViewModel
    let thumbnailLoader: ThumbnailLoader

    /// 행을 눌러 연 저장소. 값이 있는 동안 웹 페이지 화면이 올라와 있다.
    @State private var openedRepository: Repository?

    /// 썸네일의 한 변. 기본 글자 크기에서 40pt이고 글자 크기를 따라 커진다.
    @ScaledMetric(relativeTo: .body) private var scaledThumbnailSize: CGFloat = 40
    /// 썸네일이 커지는 한도. 이미지를 120px로 받으므로(3배율에서 40pt) 더 키우면 눈에 띄게 뭉개진다.
    private static let maximumThumbnailSize: CGFloat = 56

    /// 머리말(전체 수)의 글자 크기 상한. 8자리 전체 수("88,888,888개 저장소")가 폭 375pt 화면에서도
    /// 한 줄에 들어가는 가장 큰 크기다. 검색 화면의 "최근 검색" 머리말도 같은 값을 쓴다.
    static let headerMaximumTypeSize = DynamicTypeSize.accessibility3

    private var thumbnailSize: CGFloat {
        min(scaledThumbnailSize, Self.maximumThumbnailSize)
    }

    var body: some View {
        content
            .navigationDestination(item: $openedRepository) { repository in
                RepositoryWebView(repository: repository)
            }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle:
            Color.clear
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded(let totalCount, let repositories, let nextPage):
            list(totalCount: totalCount, repositories: repositories, nextPage: nextPage)
        case .empty:
            Text("검색 결과가 없습니다")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let error):
            failure(error)
        }
    }

    /// 최근 검색어 목록과 같은 이유로 `List`를 쓰지 않는다(D-46).
    private func list(
        totalCount: Int,
        repositories: [Repository],
        nextPage: SearchResultsViewModel.NextPage
    ) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                Text("\(totalCount.formatted())개 저장소")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                    // 큰 글자 크기에서 두 줄로 넘어가지 않게 한 줄로 두고 크기에 상한을 둔다.
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .dynamicTypeSize(...Self.headerMaximumTypeSize)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
                    .accessibilityIdentifier("searchResults.totalCount")

                ForEach(repositories) { repository in
                    row(repository)
                        .background {
                            if repository.id == viewModel.prefetchID {
                                visibilityProbe(for: repository.id)
                            }
                        }
                }

                footer(nextPage)
            }
            .padding(.horizontal)
        }
    }

    /// 기준 행이 스크롤 뷰의 보이는 영역에 들어오면 ViewModel에 알린다. 요청할지는 ViewModel이 정한다(D-12).
    ///
    /// `onAppear`를 쓰지 않는다. `LazyVStack`은 화면 밖의 행도 미리 만들어서, 키보드로 제출한 직후에는
    /// 스크롤하지 않아도 기준 행의 `onAppear`가 불렸다. 그래서 행의 위치로 판단한다.
    private func visibilityProbe(for id: Repository.ID) -> some View {
        Color.clear
            .onGeometryChange(for: Bool.self) { proxy in
                // 행의 좌표로 본 스크롤 뷰의 보이는 영역. 행과 겹치면 보이는 것이다.
                guard let visibleArea = proxy.bounds(of: .scrollView) else { return false }
                return visibleArea.intersects(CGRect(origin: .zero, size: proxy.size))
            } action: { isVisible in
                if isVisible {
                    viewModel.rowAppeared(id)
                }
            }
    }

    private func row(_ repository: Repository) -> some View {
        Button {
            openedRepository = repository
        } label: {
            rowLabel(repository)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("searchResults.row")
    }

    private func rowLabel(_ repository: Repository) -> some View {
        HStack(spacing: 12) {
            ThumbnailView(url: repository.avatarURL, loader: thumbnailLoader)
                .frame(width: thumbnailSize, height: thumbnailSize)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(repository.name)
                    .font(.body)
                    .lineLimit(1)
                Text(repository.ownerLogin)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
    }

    /// 목록 아래에 다음 페이지의 로딩이나 실패를 보여 준다.
    @ViewBuilder
    private func footer(_ nextPage: SearchResultsViewModel.NextPage) -> some View {
        switch nextPage {
        case .idle, .finished:
            EmptyView()
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .accessibilityIdentifier("searchResults.nextPageLoading")
        case .failed(let error):
            VStack(spacing: 12) {
                errorText(error)
                    .font(.subheadline)
                Button("다시 시도") {
                    viewModel.retryNextPage()
                }
                .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        }
    }

    private func errorText(_ error: RepositorySearchError) -> some View {
        // 요청 한도 안내는 남은 시간이 줄어들므로 1초마다 다시 그린다.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(SearchErrorMessage.text(for: error, now: context.date))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .monospacedDigit()
        }
    }

    private func failure(_ error: RepositorySearchError) -> some View {
        VStack(spacing: 16) {
            errorText(error)

            if SearchErrorMessage.canRetry(error) {
                // 남은 시간이 있어도 막지 않는다. 기기 시계가 틀리면 남은 시간도 틀리기 때문이다.
                Button("다시 시도") {
                    viewModel.retry()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
