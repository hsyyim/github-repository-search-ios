//
//  SearchView.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import SwiftUI

/// 검색 화면. 검색 바 아래에 최근 검색어, 입력 중 화면, 검색 결과 중 하나를 보여 준다.
struct SearchView: View {
    @Bindable var viewModel: SearchViewModel
    let thumbnailLoader: ThumbnailLoader

    @State private var isSearchPresented = false
    @State private var isConfirmingRemoveAll = false
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Search")
                // 기본 배치는 iOS 26에서 검색 바를 화면 아래에 둔다. 타이틀 아래에 고정한다(D-05).
                .searchable(
                    text: $viewModel.query,
                    isPresented: $isSearchPresented,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "저장소 검색"
                )
                .modifier(SearchFocus(isFocused: $isSearchFocused))
                .onSubmit(of: .search) {
                    viewModel.submit()
                }
                .alert("최근 검색어를 모두 삭제할까요?", isPresented: $isConfirmingRemoveAll) {
                    Button("삭제", role: .destructive) {
                        viewModel.removeAll()
                    }
                    Button("취소", role: .cancel) {}
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.phase {
        case .recent:
            if viewModel.recentSearches.items.isEmpty {
                message("최근 검색어가 없습니다")
            } else {
                recentList
            }
        case .typing:
            // 자동완성이 들어올 자리(#8).
            Color.clear
        case .results:
            SearchResultsView(viewModel: viewModel.results, thumbnailLoader: thumbnailLoader)
        }
    }

    /// `List`를 쓰지 않는다. iOS 17에서 첫 화면이 `List`이면 라지 타이틀이 접힌 채로 뜬다(D-05).
    private var recentList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                HStack {
                    Text("최근 검색")
                        .font(.headline)
                    Spacer()
                    Button("전체삭제") {
                        isConfirmingRemoveAll = true
                    }
                    .font(.subheadline)
                }
                .padding(.vertical, 12)

                ForEach(viewModel.recentSearches.items, id: \.keyword.text) { search in
                    row(search)
                    Divider()
                }
            }
            .padding(.horizontal)
        }
    }

    private func row(_ search: RecentSearch) -> some View {
        HStack {
            Button {
                showResults(for: search)
            } label: {
                Text(search.keyword.text)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                viewModel.remove(search)
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(search.keyword.text) 삭제")
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func showResults(for search: RecentSearch) {
        viewModel.select(search)
        // 제출했을 때와 같은 모양(타이틀 접힘, 취소 버튼)이 되게 검색 상태로 바꾼다.
        // 그러면 검색 바가 포커스를 받아 키보드가 결과를 가리므로 포커스를 바로 내린다.
        // 포커스를 내리는 `searchFocused`는 iOS 18부터 있고 iOS 18.0에서는 키보드가 내려가지
        // 않아서, 동작을 확인한 iOS 26부터만 검색 상태로 바꾼다. 그 아래에서는 타이틀이 그대로 남는다.
        if #available(iOS 26, *) {
            isSearchPresented = true
            Task { @MainActor in
                isSearchFocused = false
            }
        }
    }
}

/// 검색 바의 포커스를 연결한다. 쓰는 곳이 iOS 26부터라 같은 조건으로 건다.
private struct SearchFocus: ViewModifier {
    var isFocused: FocusState<Bool>.Binding

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.searchFocused(isFocused)
        } else {
            content
        }
    }
}
