//
//  LaunchConfigurationTests.swift
//  RepoSearchTests
//
//  Created by Hans Yim on 12/23/26.
//

import Foundation
import Testing
@testable import RepoSearch

@Suite("실행 인자 설정")
struct LaunchConfigurationTests {
    /// 실행 인자는 문자열로 들어오므로 테스트도 문자열로 넣는다.
    private func configuration(_ values: [String: String]) -> LaunchConfiguration {
        let name = "LaunchConfigurationTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        for (key, value) in values {
            defaults.set(value, forKey: key)
        }
        return LaunchConfiguration(defaults: defaults)
    }

    @Test("인자가 없으면 스텁도 시작 검색어도 없다")
    func none() {
        let configuration = configuration([:])

        #expect(configuration.stub == nil)
        #expect(configuration.initialQuery == nil)
        #expect(configuration.initialText == nil)
        #expect(configuration.resetsState == false)
    }

    @Test("resetState를 주면 저장 상태를 지우고 시작한다. 스텁과는 따로 쓸 수 있다")
    func resetState() {
        let configuration = configuration(["resetState": "YES"])

        #expect(configuration.resetsState)
        #expect(configuration.stub == nil)
    }

    @Test("stubSearch만 주면 기본 시나리오다")
    func defaults() {
        #expect(configuration(["stubSearch": "YES"]).stub == StubSearchScenario())
    }

    @Test("stubSearch가 없으면 다른 스텁 인자는 무시한다")
    func ignoredWithoutSwitch() {
        #expect(configuration(["stubTotal": "12", "stubFailPage": "2"]).stub == nil)
    }

    @Test("시나리오 값을 인자로 정한다")
    func values() {
        let configuration = configuration([
            "stubSearch": "YES",
            "stubTotal": "12",
            "stubPageSize": "5",
            "stubFailPage": "2",
            "stubFailure": "rateLimited",
            "stubDelay": "1.5",
            "stubTotalStep": "1",
            "initialQuery": "swift",
        ])

        #expect(configuration.stub == StubSearchScenario(
            total: 12, pageSize: 5, failPage: 2, failure: .rateLimited, delay: 1.5, totalStep: 1
        ))
        #expect(configuration.initialQuery == "swift")
    }

    @Test("전체 건수 0은 기본값이 아니라 0건이다")
    func zeroTotal() {
        #expect(configuration(["stubSearch": "YES", "stubTotal": "0"]).stub?.total == 0)
    }

    @Test("쓸 수 없는 값은 안전한 값으로 바꾼다")
    func invalidValues() {
        let scenario = configuration([
            "stubSearch": "YES",
            "stubTotal": "-3",
            "stubPageSize": "0",
            "stubFailPage": "0",
            "stubFailure": "unknown",
            "stubDelay": "-1",
            "stubTotalStep": "-2",
        ]).stub

        #expect(scenario == StubSearchScenario(
            total: 0, pageSize: 1, failPage: nil, failure: .network, delay: 0, totalStep: 0
        ))
    }

    @Test("시작 검색어는 스텁 없이도 쓸 수 있다")
    func initialQueryOnly() {
        let configuration = configuration(["initialQuery": "swift"])

        #expect(configuration.stub == nil)
        #expect(configuration.initialQuery == "swift")
    }

    @Test("시작 글자는 시작 검색어와 따로 읽는다")
    func initialText() {
        let configuration = configuration(["initialText": "sw"])

        #expect(configuration.initialText == "sw")
        #expect(configuration.initialQuery == nil)
    }
}
