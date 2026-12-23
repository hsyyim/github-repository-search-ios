//
//  SearchResultsUITests.swift
//  RepoSearchUITests
//
//  Created by Hans Yim on 12/23/26.
//

import XCTest

/// 검색 결과 화면의 요구사항: 목록, 총 결과 수, 행의 내용, 웹 페이지 열기, 다음 페이지.
///
/// 스텁은 Domain 값을 바로 돌려주므로 API 필드와의 대응(이름, 소유자, 썸네일 주소)은 여기서 확인되지 않는다.
/// 그 대응은 통합 테스트(`GitHubRepositorySearchServiceTests`)가 맡는다. 썸네일 이미지도 여기서 보지 않는다.
final class SearchResultsUITests: SearchUITestCase {

    /// 필수: 검색어를 입력하면 결과를 목록으로 보여 준다. 총 결과 수와 행마다 이름, 소유자가 있다.
    func testSubmittingQueryShowsTotalCountAndRows() {
        launch()

        submit("swift")

        let firstRow = resultRow(named: "swift-1")
        XCTAssertTrue(firstRow.waitForExistence(timeout: timeout))
        XCTAssertEqual(totalCount.label, "100개 저장소")
        XCTAssertTrue(firstRow.label.contains("owner1"), "행 \"\(firstRow.label)\"에 소유자가 없다")
        XCTAssertTrue(resultRow(named: "swift-2").exists)
    }

    /// 필수: 항목을 누르면 그 저장소의 웹 페이지 화면을 연다.
    ///
    /// 스텁의 저장소 주소는 없는 호스트라 페이지 내용은 확인하지 않는다. 화면이 올라오는 것까지만 본다.
    func testTappingRowOpensRepositoryWebPage() {
        launch()
        submit("swift")
        let row = resultRow(named: "swift-2")
        XCTAssertTrue(row.waitForExistence(timeout: timeout))

        row.tap()

        XCTAssertTrue(app.navigationBars["swift-2"].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.webViews.firstMatch.exists)
    }

    /// 추가: 다음 페이지를 미리 불러와 목록에 이어 붙인다.
    ///
    /// 한 페이지를 5건으로 줘서 기준 행(절반 지점)이 스크롤 없이 보이게 한다. 8건이 한 화면에 들어온다.
    /// 스크롤하면서 불러오는 동작은 여기서 보지 않는다.
    func testNextPageIsAppendedBeforeReachingTheEnd() {
        launch(stub: ["-stubTotal", "8", "-stubPageSize", "5"])

        submit("swift")

        XCTAssertTrue(resultRow(named: "swift-8").waitForExistence(timeout: timeout))
        XCTAssertEqual(resultRows.count, 8)
        XCTAssertFalse(nextPageLoading.exists)
    }

    /// 추가: 다음 페이지를 불러오는 동안 목록 아래에 로딩을 보여 준다.
    ///
    /// 2페이지가 답하지 않게 해서 로딩을 띄워 둔다. 지연만 주면 테스트 러너가 화면이 멈추기를
    /// 기다리는 동안 로딩이 끝나 버려서 볼 수 없다.
    func testLoadingIndicatorIsShownWhileNextPageLoads() {
        launch(stub: ["-stubTotal", "8", "-stubPageSize", "5", "-stubFailPage", "2", "-stubFailure", "hang"])

        submit("swift")

        XCTAssertTrue(resultRow(named: "swift-5").waitForExistence(timeout: timeout))
        XCTAssertTrue(nextPageLoading.waitForExistence(timeout: timeout))
        XCTAssertEqual(resultRows.count, 5)
    }
}
