//
//  SearchKeyword.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation

/// 검색어. 검색 실행과 최근 검색어 저장이 같은 값을 쓰도록 입력을 한 번만 정리한다.
///
/// - 앞뒤 공백과 줄바꿈을 자른다. 남는 글자가 없으면 만들어지지 않는다.
/// - 유니코드 합친 형태(NFC)로 맞춘다. 풀어쓴 한글이 그대로 저장되거나 API로 나가지 않는다.
/// - 단어 사이 공백은 건드리지 않는다.
struct SearchKeyword: Equatable, Sendable {
    let text: String

    init?(_ input: String) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        text = trimmed.precomposedStringWithCanonicalMapping
    }

    /// 대소문자를 무시하고 같은 검색어인지 본다. 표기까지 같은지는 `==`로 본다.
    func isSameKeyword(as other: SearchKeyword) -> Bool {
        text.caseInsensitiveCompare(other.text) == .orderedSame
    }

    /// 대소문자를 무시하고 `other`가 들어 있는 첫 범위. 들어 있지 않으면 `nil`이다.
    func range(of other: SearchKeyword) -> Range<String.Index>? {
        text.range(of: other.text, options: .caseInsensitive)
    }
}
