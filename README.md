# GitHub Repository Search (iOS)

GitHub 저장소를 검색하는 iOS 앱이다. 검색어를 제출하면 결과 목록을 보여 주고, 항목을 누르면 저장소 페이지를 연다. 최근 검색어를 저장해 다시 쓰고, 입력 중에는 최근 검색어로 자동완성을 보여 준다.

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

Xcode 26.6에서 `RepoSearch.xcodeproj`를 열고 iPhone 시뮬레이터로 실행한다. 서명 설정과 토큰은 필요 없다(GitHub API를 인증 없이 부른다).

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

테스트는 실제 API를 부르지 않는다. 네트워크는 모두 스텁이다.

비인증 검색 API는 분당 10회까지다. 넘으면 앱이 남은 시간과 "다시 시도"를 보여 준다.

### 스텁으로 실행하기

디버그 빌드는 실행 인자로 검색과 썸네일을 가짜 구현으로 바꿀 수 있다. 에러나 로딩처럼 실제 API로는 띄우기 어려운 화면을 볼 때 쓴다.

```sh
xcrun simctl launch booted io.github.hsyyim.RepoSearch \
  -stubSearch YES -initialQuery swift -stubFailPage 2 -stubFailure rateLimited
```

인자 목록은 [D-77](docs/DECISIONS.md), [D-82](docs/DECISIONS.md), [D-86](docs/DECISIONS.md), [D-90](docs/DECISIONS.md)에 있다.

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
│   └── ThumbnailLoader, ThumbnailView
├── Stub/           디버그 전용 가짜 Service와 실행 인자 해석
└── RepoSearchApp   의존성 조립
```

- Data와 Presentation은 Domain에 의존하고 서로는 모른다. 폴더로만 나눴기 때문에 컴파일러가 강제하지는 않는다(D-02).
- 로직 없는 UseCase는 두지 않았다. ViewModel이 Domain 프로토콜에 직접 의존한다(D-04).
- `@MainActor`는 Presentation 계층에만 명시했다. 기본 액터 격리 설정은 쓰지 않는다(D-35).
- 이름: 저장은 `Store`, API 호출은 `Service`. `Repository`는 GitHub 저장소 모델에만 쓴다(D-27).

## 주요 결정

전체 90개는 [결정 기록](docs/DECISIONS.md)에 있다. 그중 구조와 동작을 정한 것만 추렸다.

| 결정 | 이유 |
|---|---|
| 검색은 제출할 때만 실행한다(D-06) | 비인증 검색 한도가 분당 10회라 입력마다 요청하면 바로 막힌다. 입력 중 화면은 자동완성이 맡는다 |
| 검색과 결과를 한 화면에서 상태로 전환하고 `.searchable`을 쓴다(D-05, D-46, D-47) | 제출 후 검색어 유지, 취소, 타이틀 전환을 시스템이 해 준다. 검색 바 배치와 `ScrollView`는 iOS 17.5, 18.0, 26.5에서 동작을 비교해 정했다 |
| 최근 검색어 규칙을 Domain 값 타입에 둔다(D-07, D-42, D-43) | 10개 제한, 날짜 내림차순, 대소문자 무시 중복 제거, 공백 입력 무시를 저장 방식과 무관하게 테스트한다. 검색어는 만들 때 공백을 자르고 NFC로 맞춘다 |
| 저장 데이터가 손상돼도 검색은 계속된다(D-09, D-44, D-45) | 손상과 "데이터 없음"을 타입으로 구분하고, 규칙에 안 맞는 데이터는 버리지 않고 정리한다 |
| 검색 에러를 Domain 타입 하나로 올리고 취소는 넣지 않는다(D-53, D-55) | 취소는 실패가 아니라 에러 화면으로 가면 안 된다. 403은 헤더를 보고 한도 초과와 그 밖의 거절을 가른다 |
| 응답은 요청 번호가 지금 번호와 같을 때만 반영한다(D-58) | 작업 취소만 믿으면 늦게 온 이전 응답이 새 결과를 덮을 수 있다 |
| 총 개수 표시와 페이징 종료 조건을 분리한다(D-15, D-79) | `total_count`가 수십만이어도 API는 1,000건까지만 준다. 페이지 사이에 겹친 저장소는 `id`로 빼고 붙인다 |
| 다음 페이지는 마지막으로 붙인 페이지의 절반 지점 행이 실제로 보일 때 요청한다(D-78, D-85) | `LazyVStack`의 `onAppear`는 화면 밖 행에도 불려서, 스크롤하지 않아도 2페이지를 요청하는 버그가 있었다. 기준 행 하나의 위치를 관찰하는 방식으로 고쳤다 |
| 썸네일은 자체 로더를 쓴다(D-17, D-61 ~ D-65) | `AsyncImage`는 캐시와 취소를 제어할 수 없다. 메모리 캐시, 행이 사라질 때 취소, 실패 시 재시도, 작은 크기 요청(`s=120`)을 넣었다 |
| 저장소 페이지는 `WKWebView`로 열고 상태는 ViewModel이 맡는다(D-13, D-66, D-67) | 스펙이 WebView를 지정했다. 로딩, 실패, 다시 시도의 전이를 `WKWebView` 없이 단위 테스트한다 |
| 테스트는 로컬에서 두 버전으로 돌리고 CI는 빌드만 확인한다(D-40) | 호스팅 러너에서 테스트를 돌리면 테스트 2건에도 17분이 넘게 걸리거나 러너가 배정되지 않았다. 한계는 아래에 적었다 |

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
- 테스트는 196건이다(단위와 통합 182건은 Swift Testing, UI 14건은 XCTest). iOS 26.5와 iOS 17.5 시뮬레이터에서 모두 통과한다.
- UI 테스트는 Domain 값을 돌려주는 스텁을 쓰므로 API 필드 대응과 썸네일 이미지는 UI 테스트로 확인된 것이 아니다. 그 부분은 통합 테스트가 본다.

## 범위에서 뺀 것

- 가로 화면, iPad, 다국어(D-23, D-36). 다크 모드와 Dynamic Type은 시스템 기본에 맞추고 캡처로 확인했다(D-88, D-89).
- 인증 토큰(D-16). 공개 저장소에 둘 수 없고 빌드에 별도 설정이 필요해진다.
- 초성 검색(D-71), 웹 페이지 화면의 뒤로/앞으로 버튼과 Safari로 열기(D-66). 결과의 정렬과 필터는 스펙에 없어 만들지 않았다.
- 로컬 SPM 모듈화(D-03). 화면 2개 규모에는 셋업 비용이 더 크다고 봤다.

## 알려진 한계

- **회귀 확인이 로컬 실행에 의존한다.** CI는 컴파일만 확인하고, PR에 적은 테스트 결과는 제3자가 검증할 수 없다(D-40).
- **계층의 의존성 방향을 컴파일러가 강제하지 않는다.** 폴더 분리라 규칙과 리뷰로 지킨다(D-02).
- **분당 10회 한도.** 검색 한 번이 요청 한 번이고 스크롤하면 페이지마다 한 번씩 더 쓴다. 빠르게 내리면 한도 초과 안내를 만난다.
- **결과는 최대 1,000건 안팎이다.** API가 그 뒤를 주지 않는다. 순위가 페이지 사이에 바뀌면 빠지는 저장소가 생길 수 있고 클라이언트는 알 수 없다(D-79).
- **긴 검색어와 긴 저장소 이름은 한 줄에서 잘린다.** 큰 글자 크기에서는 머리말, 자동완성 날짜, 썸네일이 상한까지만 커진다(D-88, D-89).
- **View에 있는 동작은 단위 테스트가 없다.** 다음 페이지를 요청하는 위치 관찰, 웹 뷰의 이동 정책, 일치 글자 굵게 표시, 키보드 내리기가 그렇다. 앞의 것은 UI 테스트가, 나머지는 화면 확인이 맡았다(D-69, D-73, D-74, D-85).
- **재현하지 못한 현상이 있다.** iOS 17.5에서 아래쪽 로딩이 약 40초 이어진 일, iOS 26.5에서 썸네일이 몇 초간 회색으로 남은 일이 각각 한 번 있었다. 원인은 확인하지 못했고 제한 시간(검색 15초, 썸네일 10초)과 재시도로 덮었다(D-64, D-65, D-87).
- **확인하지 않은 것.** 실제 기기 실행, iOS 18.1 이상 18.x, 제한 시간에 실제로 걸린 경우, 웹 페이지 안의 `mailto:`와 새 창 링크.
- **확인 전용 경로가 디버그 빌드에 들어 있다.** 스텁과 실행 인자다. `#if DEBUG`로 묶어 릴리스 빌드에는 들어가지 않는다(D-76).
