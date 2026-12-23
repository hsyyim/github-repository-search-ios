//
//  SearchDateTextTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
import Testing
@testable import RepoSearch

@Suite("검색 날짜 문구")
struct SearchDateTextTests {
    private func date(_ iso: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: iso))
    }

    private func zone(_ identifier: String) throws -> TimeZone {
        try #require(TimeZone(identifier: identifier))
    }

    @Test("월과 일을 두 자리로 쓴다", arguments: [
        ("2026-01-05T12:00:00Z", "01. 05."),
        ("2026-12-23T12:00:00Z", "12. 23."),
        ("2026-10-09T12:00:00Z", "10. 09."),
        ("2028-02-29T12:00:00Z", "02. 29."),
    ])
    func padsMonthAndDay(iso: String, expected: String) throws {
        #expect(SearchDateText.text(for: try date(iso), timeZone: try zone("UTC")) == expected)
    }

    @Test("같은 시각이라도 시간대에 따라 날짜가 달라진다", arguments: [
        ("UTC", "12. 31."),
        ("Asia/Seoul", "01. 01."),
        ("America/Los_Angeles", "12. 31."),
    ])
    func followsTimeZone(identifier: String, expected: String) throws {
        let date = try date("2026-12-31T15:00:00Z")
        #expect(SearchDateText.text(for: date, timeZone: try zone(identifier)) == expected)
    }
}
