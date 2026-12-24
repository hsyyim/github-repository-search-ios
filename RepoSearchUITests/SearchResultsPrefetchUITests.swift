//
//  SearchResultsPrefetchUITests.swift
//  RepoSearchUITests
//
//  Created by Hans Yim on 12/24/26.
//

import XCTest

/// 다음 페이지를 요청하는 시점: 기준 행(절반 지점)이 실제로 화면에 보일 때만 요청한다.
///
/// 요청이 나갔는지는 화면의 전체 수로 본다. 스텁이 2페이지부터 전체 수를 1씩 늘려 답하고(`-stubTotalStep 1`),
/// 화면은 가장 최근 응답의 전체 수를 보여 주므로, 수가 바뀌면 다음 페이지가 온 것이다.
/// 한 페이지가 30건이라 기준 행(16번째)은 첫 화면 밖에 있다.
///
/// 요청하지 않는 것은 정해진 시간 동안만 확인한다. 스텁은 바로 답하므로 요청이 나갔다면 그 안에 수가 바뀐다.
final class SearchResultsPrefetchUITests: SearchUITestCase {
    private let stub = ["-stubTotal", "100", "-stubPageSize", "30", "-stubTotalStep", "1"]
    private let firstPageTotal = "100개 저장소"
    private let secondPageTotal = "101개 저장소"

    /// 전체 수가 2페이지의 값으로 바뀌기를 기다린다. 바뀌면 참이다.
    private func waitForSecondPage(timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "label == %@", secondPageTotal)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: totalCount)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// 키보드로 제출한 뒤 스크롤하지 않으면 다음 페이지를 요청하지 않는다.
    func testSubmittingDoesNotRequestNextPageBeforeScrolling() {
        launch(stub: stub)

        submit("swift")

        XCTAssertTrue(totalCount.waitForExistence(timeout: timeout))
        XCTAssertFalse(waitForSecondPage(timeout: 3), "스크롤하지 않았는데 다음 페이지를 요청했다")
        XCTAssertEqual(totalCount.label, firstPageTotal)
    }

    /// 최근 검색어를 눌러 검색한 뒤 스크롤하지 않으면 다음 페이지를 요청하지 않는다.
    func testSelectingRecentSearchDoesNotRequestNextPageBeforeScrolling() {
        launch(stub: stub)
        searchAndReturn("swift")

        keywordRow("swift").tap()

        XCTAssertTrue(totalCount.waitForExistence(timeout: timeout))
        XCTAssertFalse(waitForSecondPage(timeout: 3), "스크롤하지 않았는데 다음 페이지를 요청했다")
        XCTAssertEqual(totalCount.label, firstPageTotal)
    }

    /// 기준 행이 보일 때까지 내리면 다음 페이지를 요청하고, 그 직후에 3페이지를 이어서 요청하지 않는다.
    func testScrollingToTheMiddleRequestsNextPageOnce() {
        launch(stub: stub)
        submit("swift")
        XCTAssertTrue(totalCount.waitForExistence(timeout: timeout))

        // 기준 행은 16번째다. 그 행이 보일 때까지 조금씩 올린다.
        let prefetchRow = resultRow(named: "swift-16")
        var drags = 0
        while !(prefetchRow.exists && prefetchRow.isHittable) && drags < 10 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            start.press(forDuration: 0.05, thenDragTo: end)
            drags += 1
        }
        XCTAssertTrue(prefetchRow.exists && prefetchRow.isHittable, "기준 행까지 내리지 못했다")

        // 전체 수 머리말은 화면 밖으로 나가 있으므로 목록 맨 위로 돌아가서 읽는다.
        for _ in 0..<3 where !totalCount.exists {
            app.swipeDown(velocity: .fast)
        }
        XCTAssertTrue(waitForSecondPage(timeout: timeout), "기준 행이 보였는데 다음 페이지를 요청하지 않았다")
        XCTAssertEqual(totalCount.label, secondPageTotal, "다음 페이지가 붙은 직후에 그다음 페이지까지 요청했다")
    }
}
