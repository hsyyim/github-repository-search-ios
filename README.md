# GitHub Repository Search (iOS)

GitHub 저장소를 검색하는 iOS 앱이다. 검색과 결과를 한 화면에서 전환한다. 검색어가 비어 있으면 최근 검색어, 입력 중이면 최근 검색어로 만든 자동완성, 제출하면 결과 목록을 보여 주고, 항목을 누르면 저장소 페이지를 연다.

<p>
  <img src="docs/images/recent.png" width="190" alt="최근 검색어">
  <img src="docs/images/suggest.png" width="190" alt="자동완성">
  <img src="docs/images/results.png" width="190" alt="검색 결과">
  <img src="docs/images/web.png" width="190" alt="저장소 웹 페이지">
</p>

앞의 세 장은 스텁으로 띄운 화면이고(저장소 이름과 썸네일이 가짜다), 마지막 장은 실제 페이지다. iOS 26.5 시뮬레이터에서 찍었다.

- SwiftUI, iOS 17 이상, Swift 6 언어 모드(strict concurrency), 서드파티 없음
- iPhone 전용, 세로 고정

## 문서

| 문서 | 내용 |
|---|---|
| [결정 기록](docs/DECISIONS.md) | 무엇을 왜 그렇게 정했는지. 결정마다 이유와 한계를 적었다 |
| [AI 활용 요약](docs/ai/README.md) | AI를 어떻게 썼는지, 어디서 틀렸고 어떻게 바로잡았는지 |
| [세션 기록](docs/ai/) | 세션별 프롬프트 원문, AI의 제안, 작성자의 판단 |
| [작업 규칙](CLAUDE.md) | AI에게 준 규칙 |

이슈와 PR은 이 저장소의 [Issues](../../issues?q=is%3Aissue), [Pull requests](../../pulls?q=is%3Apr), [프로젝트 보드](https://github.com/users/hsyyim/projects/1)에 있다. 이슈 하나에 브랜치 하나, PR 하나로 진행했다.

## 실행 방법

Xcode 26.6(iOS 26.5 SDK)에서 `RepoSearch.xcodeproj`를 열고 iPhone 시뮬레이터로 실행한다. 서명 설정과 토큰은 필요 없다(GitHub API를 인증 없이 부른다). iOS 17.5 테스트에는 iOS 17.5 시뮬레이터 런타임이 따로 필요하다.

```sh
# 전체 테스트 (iOS 26.5)
xcodebuild test -project RepoSearch.xcodeproj -scheme RepoSearch \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO \
  -parallel-testing-enabled NO

# 전체 테스트 (iOS 17.5)
xcodebuild test -project RepoSearch.xcodeproj -scheme RepoSearch \
  -destination 'platform=iOS Simulator,name=iPhone 15,OS=17.5' CODE_SIGNING_ALLOWED=NO \
  -parallel-testing-enabled NO
```

- 테스트는 실제 API를 부르지 않는다. 네트워크는 모두 스텁이다.
- 버전마다 5 ~ 6분이 걸린다. 병렬 실행을 끈 것은 복제 시뮬레이터에서 UI 테스트 러너가 뜨지 못하는 일이 있었기 때문이다([D-95](docs/DECISIONS.md#d-95)).

### 스텁으로 실행하기

디버그 빌드는 실행 인자로 검색과 썸네일을 가짜 구현으로 바꿀 수 있다. 에러나 로딩처럼 실제 API로는 띄우기 어려운 화면을 볼 때 쓴다. 릴리스 빌드에는 들어가지 않는다([D-76](docs/DECISIONS.md#d-76)).

```sh
xcrun simctl launch booted io.github.hsyyim.RepoSearch \
  -stubSearch YES -initialQuery swift -stubFailPage 2 -stubFailure rateLimited
```

| 인자 | 뜻 | 기본값 |
|---|---|---|
| `-stubSearch YES` | 스텁을 켠다. 아래 `-stub...` 인자는 이것이 있어야 동작한다 | 꺼짐 |
| `-stubTotal 12` | 전체 결과 수 | 100 |
| `-stubPageSize 5` | 한 페이지의 건수 | 30 |
| `-stubFailPage 2` | 실패할 페이지 번호 | 없음 |
| `-stubFailure network` | 실패의 종류: `network`, `rateLimited`, `hang`(답하지 않는다) | |
| `-stubDelay 1.5` | 응답 지연(초) | 0 |
| `-stubTotalStep 1` | 페이지가 넘어갈 때마다 전체 수를 그만큼 늘려 답한다 | 0 |
| `-initialQuery swift` | 시작하자마자 그 검색어를 제출한다 | |
| `-initialText sw` | 제출하지 않고 검색 바에 글자만 채운다(자동완성 화면) | |
| `-resetState YES` | 저장된 최근 검색어를 지우고 시작한다 | |

아래 세 인자는 스텁 없이도 동작한다. 스텁 저장소의 웹 주소는 없는 호스트라서 스텁으로 띄운 앱의 웹 페이지 화면은 실패 화면이 된다([D-84](docs/DECISIONS.md#d-84)).

## 구조

```
RepoSearch/
├── Domain/         Foundation만 import한다. 엔티티, 규칙, 프로토콜
│   ├── SearchKeyword, RecentSearch, RecentSearches   검색어와 최근 검색어 규칙
│   ├── Repository, RepositorySearchPage              검색 결과
│   └── RecentSearchStore, RepositorySearchService, ThumbnailService   프로토콜
├── Data/           Domain 프로토콜의 구현. DTO → Domain 매핑은 여기서 한 번
│   ├── GitHubRepositorySearchService, GitHubThumbnailService   URLSession
│   └── UserDefaultsRecentSearchStore
├── Presentation/   @Observable ViewModel과 SwiftUI View
│   ├── SearchView(Model)             최근 검색어, 자동완성, 결과 전환
│   ├── SearchResultsView(Model)      결과 상태, 페이징
│   ├── RepositoryWebView(Model)      WKWebView
│   ├── WebNavigationPolicy           웹 뷰의 이동 규칙
│   └── ThumbnailLoader, ThumbnailView
├── Stub/           디버그 전용 가짜 Service와 실행 인자 해석
└── RepoSearchApp   의존성 조립
```

- Data와 Presentation은 Domain에 의존하고 서로는 모른다. 폴더로만 나눴기 때문에 컴파일러가 강제하지 않고 규칙과 리뷰로 지킨다([D-02](docs/DECISIONS.md#d-02)).
- 로직 없는 UseCase는 두지 않았다. ViewModel이 Domain 프로토콜에 직접 의존한다([D-04](docs/DECISIONS.md#d-04)).
- `@MainActor`는 Presentation 계층에만 명시했다. 기본 액터 격리 설정은 쓰지 않는다([D-35](docs/DECISIONS.md#d-35)).
- 이름: 저장은 `Store`, API 호출은 `Service`. `Repository`는 GitHub 저장소 모델에만 쓴다([D-27](docs/DECISIONS.md#d-27)).

먼저 볼 파일:

| 파일 | 볼 것 |
|---|---|
| [`RepoSearchApp.swift`](RepoSearch/RepoSearchApp.swift) | 의존성 조립. 전체 연결이 한눈에 보인다 |
| [`Domain/RecentSearches.swift`](RepoSearch/Domain/RecentSearches.swift) | 최근 검색어 규칙과 자동완성 일치 |
| [`Presentation/SearchResultsViewModel.swift`](RepoSearch/Presentation/SearchResultsViewModel.swift) | 결과 상태, 이전 요청 취소, 페이징과 종료 조건 |
| [`Data/GitHubRepositorySearchService.swift`](RepoSearch/Data/GitHubRepositorySearchService.swift) | 요청 조립, DTO 매핑, 에러와 한도 초과 해석 |
| [`Presentation/ThumbnailLoader.swift`](RepoSearch/Presentation/ThumbnailLoader.swift) | 캐시, 취소, 재시도 |

## 주요 결정

전체 96개는 [결정 기록](docs/DECISIONS.md)에 있다. 그중 구조와 동작을 정한 것만 추렸다.

| 결정 | 이유 |
|---|---|
| 검색은 제출할 때만 실행한다([D-06](docs/DECISIONS.md#d-06)) | 비인증 검색 한도가 분당 10회라 입력마다 요청하면 바로 막힌다. 입력 중 화면은 자동완성이 맡는다 |
| 검색과 결과를 한 화면에서 상태로 전환하고 `.searchable`을 쓴다([D-05](docs/DECISIONS.md#d-05), [D-46](docs/DECISIONS.md#d-46), [D-47](docs/DECISIONS.md#d-47)) | 제출 후 검색어 유지, 취소, 타이틀 전환을 시스템이 해 준다. 검색 바 배치와 `ScrollView`는 iOS 17.5, 18.0, 26.5에서 동작을 비교해 정했다 |
| 최근 검색어 규칙을 Domain 값 타입에 둔다([D-07](docs/DECISIONS.md#d-07), [D-42](docs/DECISIONS.md#d-42), [D-43](docs/DECISIONS.md#d-43)) | 10개 제한, 날짜 내림차순, 대소문자 무시 중복 제거, 공백 입력 무시를 저장 방식과 무관하게 테스트한다. 검색어는 만들 때 공백을 자르고 NFC로 맞춘다 |
| 저장 데이터가 손상돼도 검색은 계속된다([D-09](docs/DECISIONS.md#d-09), [D-44](docs/DECISIONS.md#d-44), [D-45](docs/DECISIONS.md#d-45)) | 손상과 "데이터 없음"을 타입으로 구분하고, 규칙에 안 맞는 데이터는 버리지 않고 정리한다 |
| 검색 에러를 Domain 타입 하나로 올리고 취소는 넣지 않는다([D-53](docs/DECISIONS.md#d-53), [D-55](docs/DECISIONS.md#d-55)) | 취소는 실패가 아니라 에러 화면으로 가면 안 된다. 403은 헤더를 보고 한도 초과와 그 밖의 거절을 가른다 |
| 응답은 요청 번호가 지금 번호와 같을 때만 반영한다([D-58](docs/DECISIONS.md#d-58)) | 작업 취소만 믿으면 늦게 온 이전 응답이 새 결과를 덮을 수 있다 |
| 총 개수 표시와 페이징 종료 조건을 분리한다([D-15](docs/DECISIONS.md#d-15), [D-79](docs/DECISIONS.md#d-79)) | `total_count`가 수십만이어도 API는 1,000건까지만 준다. 페이지 사이에 겹친 저장소는 `id`로 빼고 붙인다 |
| 다음 페이지는 마지막으로 붙인 페이지의 절반 지점 행이 실제로 보일 때 요청한다([D-78](docs/DECISIONS.md#d-78), [D-85](docs/DECISIONS.md#d-85)) | `LazyVStack`의 `onAppear`는 화면 밖 행에도 불려서, 스크롤하지 않아도 2페이지를 요청하는 버그가 있었다. 기준 행 하나의 위치를 관찰하는 방식으로 고쳤다 |
| 썸네일은 자체 로더를 쓴다([D-17](docs/DECISIONS.md#d-17), [D-61](docs/DECISIONS.md#d-61) ~ [D-65](docs/DECISIONS.md#d-65)) | `AsyncImage`는 캐시와 취소를 제어할 수 없다. 메모리 캐시, 행이 사라질 때 취소, 실패 시 재시도, 작은 크기 요청(`s=120`)을 넣었다 |
| 저장소 페이지는 `WKWebView`로 열고 상태는 ViewModel이 맡는다([D-13](docs/DECISIONS.md#d-13), [D-67](docs/DECISIONS.md#d-67), [D-91](docs/DECISIONS.md#d-91) ~ [D-93](docs/DECISIONS.md#d-93)) | 스펙이 WebView를 지정했다. 로딩, 실패, 다시 시도, 뒤로/앞으로, 이동 규칙을 `WKWebView` 없이 단위 테스트한다. 뜬 페이지에서 링크가 실패하면 페이지를 두고 안내만 한다 |

## 요구사항 대응

과제 원문은 저장소에 옮기지 않았고 요약만 적는다.

| 요구사항 | 구현 | 단위 | 통합 | UI |
|---|---|---|---|---|
| 필수: 검색어를 입력하면 결과를 보여 준다 | `SearchViewModel.submit` | ✓ | ✓ | ✓ |
| 필수: 비어 있으면 최근 검색어, 최대 10개 | `RecentSearches` | ✓ | | 표시만 |
| 필수: 날짜 기준 내림차순 | `RecentSearches` | ✓ | | ✓ |
| 필수: 개별 삭제, 전체 삭제 | `SearchViewModel` | ✓ | | ✓ |
| 필수: 앱을 다시 켜도 유지 | `UserDefaultsRecentSearchStore` | | ✓ | ✓ |
| 필수: 최근 검색어를 누르면 결과 | `SearchViewModel.select` | ✓ | | ✓ |
| 필수: 결과 목록과 총 결과 수 | `SearchResultsView` | ✓ | ✓ | ✓ |
| 필수: 썸네일, 제목, 설명의 API 필드 대응 | `GitHubRepositorySearchService`의 DTO | ✓ | ✓ | 제목과 설명이 보이는 것만 |
| 필수: 항목을 누르면 WebView | `RepositoryWebView` | ✓ | | 화면이 올라오는 것까지 |
| 추가: 입력 중 자동완성(최근 검색어, 검색 날짜) | `RecentSearches.suggestions` | ✓ | | ✓ |
| 추가: 다음 페이지를 미리 불러온다 | `SearchResultsViewModel.rowAppeared` | ✓ | | ✓ |
| 추가: 불러오는 동안 로딩 표시 | `SearchResultsView` | ✓ | | ✓ |

- 단위는 규칙과 ViewModel 상태 전이, 통합은 `URLProtocol` 스텁을 통한 Service와 실제 `UserDefaults`, UI는 스텁으로 띄운 앱의 화면 흐름이다.
- 테스트는 208건이고 iOS 26.5와 iOS 17.5 시뮬레이터에서 모두 통과한다. 단위와 통합 194건은 Swift Testing, UI 14건은 XCTest다. 건수는 테스트 함수의 수다. 매개변수 테스트는 인자가 여러 개여도 1건으로 셌다.
- UI 테스트는 Domain 값을 돌려주는 스텁을 쓰므로 API 필드 대응과 썸네일 이미지는 UI 테스트로 확인된 것이 아니다. 그 부분은 통합 테스트가 본다.
- 자동 테스트가 보지 못하는 것은 두 버전의 시뮬레이터에서 직접 확인했다: 실제 API의 검색과 페이징, 한도 초과 뒤의 "다시 시도"(첫 페이지와 다음 페이지), 실제 웹 페이지의 이동, 다크 모드와 가장 큰 글자 크기의 모든 화면, 접근성 트리의 이름과 순서. 스텁 1,000건을 끝까지 내렸을 때 메모리는 50MB에서 55MB로 늘었다(iOS 26.5 시뮬레이터).

## 범위에서 뺀 것

- 가로 화면, iPad, 다국어([D-23](docs/DECISIONS.md#d-23), [D-36](docs/DECISIONS.md#d-36)). 다크 모드와 Dynamic Type은 시스템 기본에 맞추고 캡처로 확인했다([D-88](docs/DECISIONS.md#d-88), [D-89](docs/DECISIONS.md#d-89), [D-96](docs/DECISIONS.md#d-96)).
- 인증 토큰([D-16](docs/DECISIONS.md#d-16)). 공개 저장소에 둘 수 없고 빌드에 별도 설정이 필요해진다.
- 초성 검색([D-71](docs/DECISIONS.md#d-71)), 웹 페이지를 Safari로 열기([D-66](docs/DECISIONS.md#d-66)), 웹 페이지의 `mailto:` 같은 링크로 다른 앱 열기([D-93](docs/DECISIONS.md#d-93)). 결과의 정렬과 필터는 스펙에 없어 만들지 않았다.
- 로컬 SPM 모듈화([D-03](docs/DECISIONS.md#d-03)). 화면 2개 규모에는 셋업 비용이 더 크다고 봤다.

## 알려진 한계

- **회귀 확인이 로컬 실행에 의존한다.** CI는 컴파일만 확인하고, PR에 적은 테스트 결과는 제3자가 검증할 수 없다. 호스팅 러너에서는 테스트 2건에도 17분이 넘게 걸리거나 러너가 배정되지 않았다([D-40](docs/DECISIONS.md#d-40)).
- **분당 10회 한도.** 검색 한 번이 요청 한 번이고 스크롤하면 페이지마다 한 번씩 더 쓴다. 빠르게 내리면 한도 초과 안내와 "다시 시도"를 만난다. 페이지를 키우면 덜 만나지만 모든 검색의 첫 화면이 느려져서 30건을 유지했다([D-94](docs/DECISIONS.md#d-94)).
- **결과는 최대 1,000건 안팎이다.** API가 그 뒤를 주지 않는다. 순위가 페이지 사이에 바뀌면 빠지는 저장소가 생길 수 있고 클라이언트는 알 수 없다([D-79](docs/DECISIONS.md#d-79)).
- **긴 검색어와 긴 저장소 이름은 한 줄에서 잘린다.** 큰 글자 크기에서는 머리말, 자동완성 날짜, 썸네일, 웹 페이지의 안내가 상한까지만 커진다([D-88](docs/DECISIONS.md#d-88), [D-89](docs/DECISIONS.md#d-89), [D-96](docs/DECISIONS.md#d-96)).
- **View에 있는 동작은 단위 테스트가 없다.** 다음 페이지를 요청하는 위치 관찰, 일치 글자 굵게 표시, 키보드 내리기, 웹 뷰의 이벤트를 ViewModel에 잇는 코드가 그렇다. 앞의 것은 UI 테스트가, 나머지는 화면 확인이 맡았다([D-73](docs/DECISIONS.md#d-73), [D-74](docs/DECISIONS.md#d-74), [D-85](docs/DECISIONS.md#d-85), [D-91](docs/DECISIONS.md#d-91)).
- **재현하지 못한 현상이 있다.** iOS 17.5에서 아래쪽 로딩이 약 40초 이어진 일, iOS 26.5에서 썸네일이 몇 초간 회색으로 남은 일이 각각 한 번 있었다. 원인은 확인하지 못했고 제한 시간(검색 15초, 썸네일 10초)과 재시도로 덮었다([D-64](docs/DECISIONS.md#d-64), [D-65](docs/DECISIONS.md#d-65), [D-87](docs/DECISIONS.md#d-87)).
- **확인하지 않은 것.** 실제 기기 실행, VoiceOver로 직접 조작하기(접근성 트리만 봤다), iOS 18.1 이상 18.x, 제한 시간에 실제로 걸린 경우.
