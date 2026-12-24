//
//  LaunchConfiguration.swift
//  RepoSearch
//
//  Created by Hans Yim on 12/23/26.
//

#if DEBUG
import Foundation

/// 실행 인자로 받은 확인용 설정. 디버그 빌드에만 있다.
///
/// 인자는 `-이름 값` 형식이고 `UserDefaults`의 인자 영역으로 읽는다. 저장되지 않는다.
/// 예: `-stubSearch YES -stubTotal 12 -stubPageSize 5 -stubFailPage 2 -stubFailure network -initialQuery swift`
/// `-initialText sw`는 제출 없이 검색 바에 글자만 채운다.
/// UI 테스트는 여기에 `-resetState YES`를 더해 저장된 최근 검색어 없이 시작한다.
struct LaunchConfiguration: Equatable {
    /// 검색과 썸네일을 스텁으로 바꿀 때의 시나리오. `-stubSearch YES`가 없으면 `nil`이다.
    let stub: StubSearchScenario?
    /// 시작하자마자 제출할 검색어(`-initialQuery`). 조작 없이 결과 화면까지 가는 데 쓴다.
    let initialQuery: String?
    /// 시작할 때 검색 바에 채워 둘 글자(`-initialText`). 제출하지 않으므로 입력 중 화면(자동완성)이 뜬다.
    /// `initialQuery`가 함께 있으면 `initialQuery`가 이긴다.
    let initialText: String?
    /// 시작할 때 저장된 최근 검색어를 지울지(`-resetState YES`). UI 테스트가 빈 상태에서 시작하는 데 쓴다.
    let resetsState: Bool

    init(defaults: UserDefaults) {
        if defaults.bool(forKey: "stubSearch") {
            let base = StubSearchScenario()
            let failPage = defaults.integer(forKey: "stubFailPage")
            stub = StubSearchScenario(
                total: defaults.object(forKey: "stubTotal") == nil
                    ? base.total
                    : max(0, defaults.integer(forKey: "stubTotal")),
                pageSize: defaults.object(forKey: "stubPageSize") == nil
                    ? base.pageSize
                    : max(1, defaults.integer(forKey: "stubPageSize")),
                failPage: failPage > 0 ? failPage : nil,
                failure: defaults.string(forKey: "stubFailure")
                    .flatMap(StubSearchScenario.Failure.init(rawValue:)) ?? base.failure,
                delay: max(0, defaults.double(forKey: "stubDelay")),
                totalStep: max(0, defaults.integer(forKey: "stubTotalStep"))
            )
        } else {
            stub = nil
        }
        initialQuery = defaults.string(forKey: "initialQuery")
        initialText = defaults.string(forKey: "initialText")
        resetsState = defaults.bool(forKey: "resetState")
    }
}

/// 스텁 검색 Service가 흉내 낼 상황.
struct StubSearchScenario: Equatable, Sendable {
    enum Failure: String, Sendable {
        /// 서버에 닿지 못했다.
        case network
        /// 요청 한도를 넘었다. 60초 뒤에 풀린다고 답한다.
        case rateLimited
        /// 답하지 않는다. 로딩 화면을 띄워 두는 데 쓴다.
        case hang
    }

    /// 검색어에 맞는 저장소의 전체 수(`-stubTotal`). 0이면 결과가 없다.
    var total = 100
    /// 한 페이지의 건수(`-stubPageSize`). 작게 주면 목록의 끝이 스크롤 없이 보인다.
    var pageSize = 30
    /// 실패할 페이지(`-stubFailPage`, 1부터). `nil`이면 실패하지 않는다.
    var failPage: Int?
    /// `failPage`에서 일어날 일(`-stubFailure`).
    var failure = Failure.network
    /// 모든 응답 앞에 두는 지연(`-stubDelay`, 초).
    var delay: TimeInterval = 0
    /// 페이지가 넘어갈 때마다 전체 수에 더하는 값(`-stubTotalStep`). 2페이지는 `total + totalStep`이라고 답한다.
    /// 화면의 전체 수가 바뀌는 것으로 다음 페이지가 왔는지 알 수 있다. 돌려주는 저장소는 바뀌지 않는다.
    var totalStep = 0
}
#endif
