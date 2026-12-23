//
//  SearchScreenUITests.swift
//  RepoSearchUITests
//
//  Created by Hans Yim on 12/23/26.
//

import XCTest

/// 검색 화면의 요구사항: 최근 검색어(표시, 정렬, 삭제, 유지, 선택)와 자동완성.
///
/// 최대 10개 제한은 여기서 보지 않는다. 11번 입력해야 해서 Domain 단위 테스트(`RecentSearchesTests`)가 맡는다.
final class SearchScreenUITests: SearchUITestCase {

    /// 필수: 검색어가 비어 있으면 최근 검색어를 보여 준다. 검색 날짜 내림차순이다.
    func testRecentSearchesAreShownNewestFirstWhenQueryIsEmpty() {
        launch()
        XCTAssertTrue(app.staticTexts["최근 검색어가 없습니다"].waitForExistence(timeout: timeout))

        searchAndReturn("swift")
        searchAndReturn("kotlin")

        XCTAssertEqual(keywordRows.count, 2)
        XCTAssertLessThan(keywordRow("kotlin").frame.minY, keywordRow("swift").frame.minY)
    }

    /// 필수: 최근 검색어를 하나씩 지울 수 있다.
    func testRemovingOneRecentSearchKeepsTheOthers() {
        launch()
        searchAndReturn("swift")
        searchAndReturn("kotlin")

        app.buttons["swift 삭제"].tap()

        XCTAssertTrue(keywordRow("swift").waitForNonExistence(timeout: timeout))
        XCTAssertTrue(keywordRow("kotlin").exists)
    }

    /// 필수: 최근 검색어를 전부 지울 수 있다. 확인 창을 거친다.
    func testRemovingAllRecentSearchesAfterConfirmation() {
        launch()
        searchAndReturn("swift")
        searchAndReturn("kotlin")

        app.buttons["전체삭제"].tap()
        let confirm = app.alerts.buttons["삭제"]
        XCTAssertTrue(confirm.waitForExistence(timeout: timeout))
        confirm.tap()

        XCTAssertTrue(app.staticTexts["최근 검색어가 없습니다"].waitForExistence(timeout: timeout))
        XCTAssertEqual(keywordRows.count, 0)
    }

    /// 필수: 최근 검색어는 앱을 다시 켜도 남아 있다.
    func testRecentSearchesSurviveRelaunch() {
        launch()
        searchAndReturn("swift")

        app.terminate()
        launch(reset: false)

        XCTAssertTrue(keywordRow("swift").waitForExistence(timeout: timeout))
    }

    /// 필수: 최근 검색어를 누르면 그 검색어의 결과를 보여 준다.
    func testTappingRecentSearchShowsItsResults() {
        launch()
        searchAndReturn("swift")

        keywordRow("swift").tap()

        XCTAssertTrue(resultRow(named: "swift-1").waitForExistence(timeout: timeout))
        XCTAssertEqual(searchField.value as? String, "swift")
    }

    /// 추가: 입력 중에는 최근 검색어에서 찾은 자동완성을 검색 날짜와 함께 보여 준다. 누르면 검색한다.
    func testTypingShowsMatchingRecentSearchesWithSearchDate() {
        launch()
        searchAndReturn("swift")
        searchAndReturn("kotlin")

        type("wi")

        let suggestion = keywordRow("swift")
        XCTAssertTrue(suggestion.waitForExistence(timeout: timeout))
        XCTAssertEqual(keywordRows.count, 1, "일치하지 않는 kotlin은 나오지 않는다")
        XCTAssertTrue(
            suggestion.label.contains(todayText()),
            "행 \"\(suggestion.label)\"에 검색 날짜 \(todayText())가 없다"
        )

        suggestion.tap()

        XCTAssertTrue(resultRow(named: "swift-1").waitForExistence(timeout: timeout))
    }

    /// 오늘 날짜를 화면과 같은 형식(`MM. dd.`)으로 만든다. 자정을 걸쳐 실행하면 어긋날 수 있다.
    private func todayText() -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: Date())
        return String(format: "%02d. %02d.", parts.month ?? 0, parts.day ?? 0)
    }
}
