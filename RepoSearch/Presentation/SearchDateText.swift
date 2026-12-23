//
//  SearchDateText.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation

/// 자동완성 항목에 보여 줄 검색 날짜 문구.
enum SearchDateText {
    /// `MM. dd.` 형식. 기기의 달력과 지역 설정에 상관없이 그레고리력의 월과 일을 두 자리로 쓴다.
    static func text(for date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.month, .day], from: date)
        return String(format: "%02d. %02d.", components.month ?? 0, components.day ?? 0)
    }
}
