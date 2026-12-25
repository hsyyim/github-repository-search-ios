//
//  SearchUITestCase.swift
//  RepoSearchUITests
//
//  Created by Hans Yim on 12/23/26.
//

import XCTest

/// 시나리오 UI 테스트의 공통 부분: 스텁으로 앱을 띄우고, 검색 바를 조작하고, 화면 요소를 찾는다.
///
/// 네트워크는 앱 안의 스텁이 대신한다(`-stubSearch YES`). 실제 API와 실제 웹 페이지를 부르지 않는다.
/// 스텁의 저장소는 검색어가 `swift`이면 이름이 `swift-1`, `swift-2`, ... 소유자가 `owner1`, `owner2`, ...다.
/// 취소 버튼과 타이틀 접힘은 iOS 버전마다 달라서 단언하지 않는다.
@MainActor
class SearchUITestCase: XCTestCase {
    let app = XCUIApplication()

    /// 화면이 바뀌기를 기다리는 시간. 스텁은 지연이 없으면 바로 답한다.
    let timeout: TimeInterval = 5

    /// 앱을 띄운 뒤 첫 화면이 준비되기를 기다리는 시간.
    ///
    /// 복제 시뮬레이터에서 처음 도는 UI 테스트는 앱이 뜨는 데 오래 걸려서, 화면 전환용 시간으로는 모자랐다
    /// (iOS 26.5 전체 실행에서 두 번 실패).
    let launchTimeout: TimeInterval = 30

    nonisolated override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: 실행

    /// 스텁으로 앱을 띄우고 첫 화면(검색 바)이 준비될 때까지 기다린다.
    /// `reset`이 참이면 저장된 최근 검색어를 지우고 시작한다.
    func launch(reset: Bool = true, stub arguments: [String] = []) {
        app.launchArguments = ["-stubSearch", "YES"] + arguments + (reset ? ["-resetState", "YES"] : [])
        app.launch()
        XCTAssertTrue(
            searchField.waitForExistence(timeout: launchTimeout),
            "앱을 띄운 뒤 \(Int(launchTimeout))초 안에 검색 바가 나타나지 않았다"
        )
    }

    // MARK: 검색 바

    var searchField: XCUIElement {
        app.searchFields.firstMatch
    }

    /// 검색 바에 입력하고 키보드의 검색 키로 제출한다.
    func submit(_ text: String) {
        type(text)
        app.typeText("\n")
    }

    /// 검색 바에 입력만 한다. 제출하지 않는다.
    func type(_ text: String) {
        focusSearchField()
        app.typeText(text)
    }

    /// 검색 바를 눌러 포커스를 주고, 포커스가 잡힐 때까지 기다린다.
    ///
    /// 누른 직후에 바로 입력하면 포커스가 잡히기 전이라 입력이 실패하는 일이 있었다
    /// (iOS 26.5 전체 실행에서 한 번). 잡히지 않으면 다시 누른다.
    func focusSearchField() {
        XCTAssertTrue(searchField.waitForExistence(timeout: timeout))
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        for _ in 0..<3 {
            searchField.tap()
            let expectation = XCTNSPredicateExpectation(predicate: focused, object: searchField)
            if XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed { return }
        }
        XCTFail("검색 바가 포커스를 받지 못했다")
    }

    /// 검색 바의 글자를 지운다. 지울 글자 수만큼 삭제 키를 보낸다.
    func clearSearchField(count: Int) {
        focusSearchField()
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: count))
    }

    /// 검색하고 결과의 첫 행이 나올 때까지 기다린 뒤, 검색 바를 비워 최근 검색어 화면으로 돌아온다.
    func searchAndReturn(_ text: String) {
        submit(text)
        XCTAssertTrue(resultRows.firstMatch.waitForExistence(timeout: timeout))
        clearSearchField(count: text.count)
        XCTAssertTrue(keywordRow(text).waitForExistence(timeout: timeout))
    }

    // MARK: 화면 요소

    /// 최근 검색어와 자동완성의 행. 두 목록이 같은 행을 쓴다.
    var keywordRows: XCUIElementQuery {
        app.buttons.matching(identifier: "search.keywordRow")
    }

    /// 그 검색어가 들어 있는 행. 자동완성 행은 이름 뒤에 날짜가 붙으므로 시작 부분으로 찾는다.
    func keywordRow(_ keyword: String) -> XCUIElement {
        keywordRows.matching(NSPredicate(format: "label BEGINSWITH %@", keyword)).firstMatch
    }

    var resultRows: XCUIElementQuery {
        app.buttons.matching(identifier: "searchResults.row")
    }

    /// 그 이름의 저장소 행. 행의 이름은 "이름, 소유자"로 읽힌다.
    func resultRow(named name: String) -> XCUIElement {
        resultRows.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
    }

    var totalCount: XCUIElement {
        app.staticTexts["searchResults.totalCount"]
    }

    var nextPageLoading: XCUIElement {
        app.descendants(matching: .any)["searchResults.nextPageLoading"]
    }
}
