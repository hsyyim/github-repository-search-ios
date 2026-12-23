//
//  SearchKeywordTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/22/26.
//

import Foundation
import Testing
@testable import RepoSearch

@Suite("검색어 생성과 비교")
struct SearchKeywordTests {
    @Test("공백이 없는 입력은 그대로 만들어진다")
    func keepsPlainInput() throws {
        let keyword = try #require(SearchKeyword("swift"))
        #expect(keyword.text == "swift")
    }

    @Test("앞뒤 공백과 줄바꿈을 자른다")
    func trimsSurroundingWhitespace() throws {
        let keyword = try #require(SearchKeyword("  swift \n"))
        #expect(keyword.text == "swift")
    }

    @Test("공백뿐인 입력은 만들어지지 않는다", arguments: ["", " ", "\n\t", "   \n  "])
    func rejectsBlankInput(input: String) {
        #expect(SearchKeyword(input) == nil)
    }

    @Test("단어 사이 공백은 유지한다")
    func keepsInnerWhitespace() throws {
        let keyword = try #require(SearchKeyword("swift  ui"))
        #expect(keyword.text == "swift  ui")
    }

    @Test("풀어쓴 한글은 합친 형태로 맞춘다")
    func normalizesDecomposedHangul() throws {
        let decomposed = "한글".decomposedStringWithCanonicalMapping
        #expect(decomposed.unicodeScalars.count == 6)

        let keyword = try #require(SearchKeyword(decomposed))
        #expect(keyword.text.unicodeScalars.count == 2)
        #expect(Array(keyword.text.utf8) == Array("한글".precomposedStringWithCanonicalMapping.utf8))
    }

    @Test("대소문자만 다르면 같은 검색어이고, 표기는 다르다")
    func comparesCaseInsensitively() throws {
        let upper = try #require(SearchKeyword("Swift"))
        let lower = try #require(SearchKeyword("swift"))
        #expect(upper.isSameKeyword(as: lower))
        #expect(upper != lower)
    }

    @Test("글자가 다른 한글은 다른 검색어다")
    func distinguishesDifferentHangul() throws {
        let first = try #require(SearchKeyword("한글"))
        let second = try #require(SearchKeyword("한굴"))
        #expect(!first.isSameKeyword(as: second))
    }

    @Test("호환 자모로 따로 입력한 글자는 합친 글자와 다른 검색어다")
    func distinguishesCompatibilityJamo() throws {
        let jamo = try #require(SearchKeyword("ㅎㅏㄴ"))
        let syllable = try #require(SearchKeyword("한"))
        #expect(!jamo.isSameKeyword(as: syllable))
    }
}

@Suite("검색어 포함 일치")
struct SearchKeywordRangeTests {
    @Test("대소문자를 무시하고 들어 있는 범위를 찾는다", arguments: [
        ("RxSwift", "swift", "Swift"),
        ("RxSwift", "RX", "Rx"),
        ("swift", "swift", "swift"),
        ("swift ui kit", "ui", "ui"),
        ("스위프트", "위프", "위프"),
    ])
    func findsRange(text: String, part: String, matched: String) throws {
        let keyword = try #require(SearchKeyword(text))
        let typed = try #require(SearchKeyword(part))
        let range = try #require(keyword.range(of: typed))
        #expect(keyword.text[range] == matched)
    }

    @Test("여러 번 들어 있으면 첫 범위다")
    func findsFirstRange() throws {
        let keyword = try #require(SearchKeyword("swift-swift"))
        let typed = try #require(SearchKeyword("swift"))
        let range = try #require(keyword.range(of: typed))
        #expect(range.lowerBound == keyword.text.startIndex)
    }

    @Test("들어 있지 않으면 범위가 없다", arguments: [
        ("swift", "swiftui"),
        ("swift", "kotlin"),
        ("스위프트", "슾"),
    ])
    func findsNothing(text: String, part: String) throws {
        let keyword = try #require(SearchKeyword(text))
        let typed = try #require(SearchKeyword(part))
        #expect(keyword.range(of: typed) == nil)
    }

    @Test("풀어쓴 한글로 입력해도 찾는다")
    func findsDecomposedHangul() throws {
        let keyword = try #require(SearchKeyword("한글 검색"))
        let part = try #require(SearchKeyword("한글".decomposedStringWithCanonicalMapping))
        let range = try #require(keyword.range(of: part))
        #expect(keyword.text[range] == "한글")
    }
}
