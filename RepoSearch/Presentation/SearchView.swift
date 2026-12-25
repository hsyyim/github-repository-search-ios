//
//  SearchView.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import SwiftUI

/// 검색 화면. 검색 바 아래에 최근 검색어, 자동완성, 검색 결과 중 하나를 보여 준다.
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
                // 기본 배치는 iOS 26에서 검색 바를 화면 아래에 둔다. 타이틀 아래에 고정한다(D-46).
                .searchable(
                    text: $viewModel.query,
                    isPresented: $isSearchPresented,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "저장소 검색"
                )
                // 저장소 이름은 사전에 없는 글자가 많다. 자동 수정이 켜져 있으면 검색 키를 누를 때
                // "tca"가 다른 단어로 바뀌어 검색되고 그대로 저장된다. 첫 글자 대문자도 끈다.
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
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
            suggestionList
        case .results:
            SearchResultsView(viewModel: viewModel.results, thumbnailLoader: thumbnailLoader)
        }
    }

    /// 머리말 줄의 글자 크기 상한. "최근 검색"과 "전체삭제"는 접근성 4단계까지 한 줄에 들어가지만,
    /// 결과 화면의 머리말(전체 수)과 같은 값으로 맞춘다.
    private static let headerMaximumTypeSize = SearchResultsView.headerMaximumTypeSize
    /// 더 좁은 화면에서 상한으로도 넘칠 때 줄어드는 한도.
    private static let headerMinimumScale = 0.8
    /// 자동완성 행의 검색 날짜가 커지는 한도. 이보다 크면 검색어가 들어갈 자리가 거의 남지 않는다.
    private static let dateMaximumTypeSize = DynamicTypeSize.accessibility1

    /// `List`를 쓰지 않는다. iOS 17에서 첫 화면이 `List`이면 라지 타이틀이 접힌 채로 뜬다(D-46).
    private var recentList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                HStack {
                    Text("최근 검색")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .lineLimit(1)
                        .minimumScaleFactor(Self.headerMinimumScale)
                    Spacer()
                    Button("전체삭제") {
                        isConfirmingRemoveAll = true
                    }
                    .font(.subheadline)
                    .lineLimit(1)
                    .minimumScaleFactor(Self.headerMinimumScale)
                }
                // 머리말과 전체삭제가 한 줄에 들어가게 이 줄만 글자 크기에 상한을 둔다.
                .dynamicTypeSize(...Self.headerMaximumTypeSize)
                .padding(.vertical, 12)

                ForEach(viewModel.recentSearches.items, id: \.keyword.text) { search in
                    row(search, title: Text(search.keyword.text), removable: true)
                }
            }
            .padding(.horizontal)
        }
    }

    /// 자동완성. 입력한 글자가 들어 있는 최근 검색어를 검색 날짜와 함께 보여 준다. 없으면 비워 둔다.
    private var suggestionList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(viewModel.suggestions, id: \.keyword.text) { search in
                    row(
                        search,
                        title: Text(highlightedTitle(of: search)),
                        date: SearchDateText.text(for: search.searchedAt)
                    )
                }
            }
            .padding(.horizontal)
        }
    }

    /// 최근 검색어와 자동완성이 함께 쓰는 행. 자동완성은 날짜가 있고 삭제 버튼이 없다.
    private func row(
        _ search: RecentSearch,
        title: Text,
        date: String? = nil,
        removable: Bool = false
    ) -> some View {
        HStack(spacing: 0) {
            Button {
                showResults(for: search)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "clock")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    title
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let date {
                        Text(date)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            // 날짜가 줄바꿈되거나 검색어 자리를 밀어내지 않게 한 줄로 두고 크기에 상한을 둔다.
                            .lineLimit(1)
                            .fixedSize()
                            .dynamicTypeSize(...Self.dateMaximumTypeSize)
                    }
                }
                // 행 사이에 구분선이 없으므로 큰 글자 크기에서 글자가 붙지 않게 위아래를 띄운다.
                .padding(.vertical, 4)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search.keywordRow")

            if removable {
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
    }

    /// 입력한 글자와 일치하는 부분을 굵게 한 검색어.
    private func highlightedTitle(of search: RecentSearch) -> AttributedString {
        let text = search.keyword.text
        var title = AttributedString(text)
        if let typed = SearchKeyword(viewModel.query),
           let match = search.keyword.range(of: typed),
           let range = Range(match, in: title) {
            title[range].font = .body.bold()
        }
        return title
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func showResults(for search: RecentSearch) {
        viewModel.select(search)
        if #available(iOS 26, *) {
            // 제출했을 때와 같은 모양(타이틀 접힘, 취소 버튼)이 되게 검색 상태로 바꾼다.
            // 그러면 검색 바가 포커스를 받아 키보드가 결과를 가리므로 포커스를 바로 내린다.
            // 포커스를 내리는 `searchFocused`는 iOS 18부터 있고 iOS 18.0에서는 키보드가 내려가지
            // 않아서, 동작을 확인한 iOS 26부터만 검색 상태로 바꾼다. 그 아래에서는 타이틀이 그대로 남는다.
            isSearchPresented = true
            Task { @MainActor in
                isSearchFocused = false
            }
        } else {
            // 검색 바에 포커스가 있는 채로(입력 중인 자동완성, 검색 바를 누른 뒤의 최근 검색어)
            // 항목을 누르면 키보드가 남아 결과를 가린다. 직접 제출했을 때처럼 키보드를 내린다.
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder),
                to: nil,
                from: nil,
                for: nil
            )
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
