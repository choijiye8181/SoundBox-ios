# SoundBox (아이폰)

혼자 쓰는 음악 앱. 유튜브에서 고른 곡을 아이폰에 저장하고, 플레이리스트로 정리해 듣는다.

아직 없는 기능: 유튜브 재생목록 한꺼번에 저장, 백업과 복원, 음악 내보내기, 안드로이드 앱의 음악 가져오기.

## 설치 (윈도우)

1. GitHub의 **Actions** → **아이폰 앱 빌드** → **Run workflow**를 누른다.
2. 끝나면 그 빌드 아래 **Artifacts**에서 `SoundBox-ipa`를 받아 압축을 푼다.
3. `SoundBox.ipa`를 Sideloadly에 끌어다 놓고 설치한다.
4. 처음이면 아이폰에서 개발자 모드를 켜고, 설정 → 일반 → VPN 및 기기 관리에서 앱을 신뢰한다.

저장이 안 되면 **설정 → 저장 기록 복사**를 눌러 그대로 전달한다. 영상 주소의 접속 정보는 기록에 남지 않는다.

## 구성

- `Core` 보관함, 재생 순서, 가사, 소리 크기 계산. `swift test --package-path Core`
- `App` 화면, 저장, 재생, 유튜브 탐색
- `Tests` 저장한 파일을 보관함에 넣고 재생하는 시험, `LiveTests`는 실제 유튜브 접속
- `UITests` 화면 찍기, 목록 편집, 메뉴를 빠르게 오가는 시험 (빌드할 때 `simulator`를 켜면 돈다)
- `project.yml` XcodeGen 설정. Xcode 프로젝트는 빌드할 때 만든다

## 사용한 라이브러리

[YouTubeKit](https://github.com/alexeichhorn/YouTubeKit) (MIT). 유튜브가 방식을 바꿔 저장이 막히면 `project.yml`의 `revision`을 새 버전으로 바꾸고 다시 빌드한다. 원격 서버 기능은 쓰지 않는다.
