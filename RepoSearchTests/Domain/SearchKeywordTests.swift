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
