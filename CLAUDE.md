# GitHub 저장소 검색 앱 (iOS 사전과제)

결정 사항: @docs/DECISIONS.md
현재 상태: docs/HANDOFF.md (세션 시작 시 읽는다)
요구사항 요약: docs/ai/2026-12-21-s01-i00-requirements.md

## 고정 조건
- SwiftUI, iOS 17+, Swift 6 언어 모드(strict concurrency), 서드파티 없음.
- 계층은 Domain / Data / Presentation. 폴더로 나눈다.
  - Domain은 Foundation만 import한다. Data와 Presentation은 Domain에 의존하고, 서로는 모른다.
  - 로직 없는 UseCase를 만들지 않는다. ViewModel이 Domain 프로토콜에 직접 의존한다.
  - 매핑은 DTO → Domain 한 번뿐이다. View는 Domain 엔티티를 그대로 쓴다.
- 이름 규칙: 저장은 `Store`, API 호출은 `Service`. `Repository`는 도메인 모델(GitHub 저장소)에만 쓴다.
- 기본 액터 격리 설정을 쓰지 않는다. `@MainActor`는 ViewModel, View, 그리고 View가 직접 쓰는 Presentation의 상태 보유 타입(`ThumbnailLoader`)에만 명시한다.
- 새 Swift 파일에는 Xcode 템플릿 형식의 헤더 주석을 넣고 작성자는 `Hans Yim`으로 통일한다.
- 구현 순서: 검색 화면 → 검색 결과 화면 → 추가 기능(필수 완료 후).

## 작업 방식
- 이슈 1개 = 브랜치 1개 = PR 1개. 머지는 일반 머지 커밋. 기본 브랜치는 `main`.
  - 예외는 초기 커밋 하나뿐이다(작업 규칙 문서와 세션 01 기록).
- 구현 전에 접근 방식을 제안하고 사용자 결정을 기다린다. 승인 전에는 코드를 쓰지 않는다.
- 사용자 설계에 문제가 보이면 따르지 말고 근거와 함께 반박한다.
- 이슈 범위 밖의 변경은 하지 않는다. 필요하면 새 이슈로 제안한다.
- 스펙에 없는 판단이 필요하면 추측하지 말고 선택지와 장단점을 제시한다.
- PR을 만들기 전에 종료 루틴(`/session-end`)을 실행했는지 확인한다. 안 했으면 먼저 실행한다.
- 확인용 임시 코드(임시 UI 테스트, 임시 주소, 로그)를 넣기 전에 그때까지의 변경을 먼저 커밋한다. 작업 트리가 깨끗한 상태에서만 임시 코드를 넣는다.
  - 임시 코드는 `git restore <파일>`과 임시 파일 삭제로 되돌리고, `git status`가 깨끗한지 확인한다. 커밋 안 된 변경이 있는 파일에 `git checkout`이나 `git restore`를 쓰지 않는다.

## 기록
- 세션 기록: `docs/ai/YYYY-MM-DD-sNN-iNN-주제.md`. sNN은 세션 번호, iNN은 이슈 번호(이슈 없으면 i00).
  - 한 세션에서 이슈가 바뀌면 파일을 나눈다.
  - 내용: 프롬프트 원문, Claude 제안, 사용자 판단.
  - 프롬프트 원문은 `.claude/prompt-log/`의 로그에서 옮긴다. 가림 처리 외에는 고치지 않는다.
  - 그 이슈의 PR에 포함한다.
- 확정된 결정은 `docs/DECISIONS.md`에 한 줄로 추가한다. 이유는 그 문서만 읽어도 판단 근거가 보이게 쓴다. 뒤집힌 결정은 지우지 않고 상태를 바꾼다.
- 세션 종료 시 `docs/HANDOFF.md`를 덮어쓴다.

## 공개 저장소 주의
- 과제 URL과 과제 원문 인용을 저장소에 남기지 않는다. 요약만 쓰고, 가린 곳에는 가렸다고 적는다.
- 예시 이미지(`예시*.png`)와 `.claude/prompt-log/`는 커밋하지 않는다.
- 토큰, 개인 정보를 커밋하지 않는다.

## 빌드와 테스트
- 테스트는 단위, 통합, UI 세 층. 모든 테스트는 네트워크를 스텁으로 대체한다. 실제 API를 부르지 않는다.
- 테스트는 로컬에서 실행한다. PR을 만들기 전에 iOS 26.5와 iOS 17.5 시뮬레이터 양쪽에서 전체 테스트를 돌리고 결과(명령, 환경, 건수, 통과 여부)를 PR 본문에 적는다. 푸시 뒤에 코드를 바꿨으면 다시 돌리고 PR 본문을 고친다(D-40).
- GitHub Actions는 PR마다 빌드만 확인한다(`macos-26-intel`, Xcode 26.6). 앱과 테스트 코드를 컴파일하고, 시뮬레이터는 띄우지 않으며 테스트는 실행하지 않는다.
- iOS 17 실행은 로컬 iOS 17.5 시뮬레이터의 전체 테스트로 확인한다.
- 단위와 통합 테스트는 Swift Testing, UI 테스트는 XCTest로 쓴다.
- 명령어(저장소 루트에서 실행):
  - 전체 테스트(iOS 26.5): `xcodebuild test -project RepoSearch.xcodeproj -scheme RepoSearch -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO`
  - 단위와 통합만: 위 명령에 `-only-testing:RepoSearchTests` 추가
  - CI와 같은 빌드 확인: `xcodebuild build-for-testing -project RepoSearch.xcodeproj -scheme RepoSearch -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`
  - 전체 테스트(iOS 17.5): `xcodebuild test -project RepoSearch.xcodeproj -scheme RepoSearch -destination 'platform=iOS Simulator,name=iPhone 15,OS=17.5' CODE_SIGNING_ALLOWED=NO`
