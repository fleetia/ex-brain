<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/icon-dark.svg">
  <img src=".github/assets/icon.svg" alt="AI Session Kit" width="64" height="64">
</picture>

# ex-brain 기록 킷

AI와 여러 대화에 걸쳐 하는 일을 기록하고 이어가는 도구이며, 배포 이름 `ai-session-kit`의 원본 저장소입니다. 한 번 묻고 끝나는 질문보다는 보고서나 메일, 회의 정리, 앱·웹 만들기, 이사·여행·세금 같은 일에 씁니다. 새 AI를 설치하는 대신 **AI가 일하는 규칙과 다음 대화용 인수인계 방식**을 붙여서, 이전 결정과 남은 일을 놓치거나 초안·제안을 완료처럼 말하는 일을 줄입니다.

회사 컴퓨터에서는 쓰기 전에 허용된 AI 도구인지, 사내 규정에 맞는지 먼저 확인하세요.

## 무엇이 달라지나

- `20.work/내-업무.md`를 두면 양식, 말투, 사내 금지 정보에 맞춰 업무 초안을 씁니다. 회의 메모를 결정, 할 일, 미결 쟁점으로 나누고 주간 보고 초안도 만듭니다.
- 업무 결과는 `초안`, `반영`, `확인`, `전달`로 구분합니다. 메일 보내기나 일정 등록처럼 밖으로 나가는 일은 승인 뒤에만 실행합니다.
- 개발 작업은 개발 도우미 `ex-brain-dev`나 setup 스크립트를 씁니다. 원하는 결과를 말하면 확인할 수 있는 동작으로 정리해 구현합니다. 결과는 `제안`, `구현`, `검증`, `전달`로 나눕니다.
- 대화가 길어져 안전하게 끊을 때면 AI가 정리를 한 번 제안합니다. 동의하면 결정, 검증, 남은 일, 회신 대기를 내 컴퓨터의 마크다운 파일로 남깁니다.
- 새 대화에서 "이어서 하자"라고 하면 저장된 기록을 찾아 이어갑니다. 개발 작업은 실제 코드 상태도 확인합니다. 기록에 코드를 복사하지 않으므로 커밋하지 않은 변경은 원래 작업 폴더에 남아 있어야 합니다.

처음 쓴다면 [앱 사용자 안내](readmes/README-app.md)부터 읽으세요. 터미널 설치는 [CLI 사용자 안내](readmes/README-cli.md)를 참고하세요.

## Claude 앱에서 설치하기 (터미널 없이, 자동 업데이트)

개발을 하지 않아도 회사 업무, 이사 준비, 여행 계획, 연말정산 자료 정리에 쓸 수 있습니다. Claude 앱 플러그인으로 설치하면 setup 스크립트 없이 쓰고 새 버전도 자동으로 받습니다.

1. 웹이나 데스크톱 Claude 앱에서 **Customize > Plugins**를 엽니다.
2. **Add > Add marketplace**를 눌러 `fleetia/ex-brain`을 입력합니다.
3. **ex-brain 기록 킷**을 추가합니다. 앱이나 웹사이트도 만든다면 **ex-brain 개발 도우미**도 함께 추가하세요.
4. 추가한 마켓플레이스에서 **Sync automatically**를 켜면 새 버전이 자동으로 반영됩니다.

기록을 파일로 남기려면 **Claude 데스크톱 앱의 Cowork**에서 기록용 폴더를 골라 쓰세요. 처음 "정리해줘"라고 하면 기록 구조를 만들지 묻습니다. 일반 채팅에서도 스킬은 동작하지만 대화가 끝나면 사라지는 공간입니다. 파일 대신 화면에만 보여 줍니다.

Claude Code에서는 `/plugin install ex-brain --marketplace fleetia/ex-brain`으로 설치합니다. `/plugin`의 **Marketplaces**에서 `fleetia-ex-brain`의 auto-update도 켜세요. 앱이나 웹사이트도 만든다면 `/plugin install ex-brain-dev --marketplace fleetia/ex-brain`으로 개발 도우미를 추가합니다.

플러그인 방식에는 대화를 시작할 때 진행 중인 기록 개수 안내, 민감정보 사전 검사, 주간·월간 자동 요약이 빠집니다. 이 기능이 필요하면 아래 setup 스크립트로 설치하세요.

## ai-session-kit 원본 저장소

ex-brain 기록 킷(`ai-session-kit`)의 **단일 원본**입니다. 이 폴더를 직접 배포하지 말고, build.sh로 만든 산출물을 배포합니다.

## 구조

- `skills/` `hooks/` `scripts/` `vault-template/` `setup.sh` `setup.ps1` `uninstall.sh` `uninstall.ps1` — 기능 구현·오류 추적·local 미리보기·변경 확인과 세션 기록을 포함한 macOS·Linux·Windows 공통 킷 본체
- `readmes/README-cli.md` — 터미널·Claude Code 사용자용 안내
- `readmes/README-app.md` — Claude/Codex 앱 사용자용 안내 (일반인)
- `build.sh` — `dist/cli`, `dist/app` 산출물 생성 (README만 다르고 코드는 동일)
- `tests/` — vault 규칙과 실제 release artifact 검증

## 배포 절차 (CI 자동)

Claude 앱·Claude Code plugin 사용자는 `.claude-plugin/marketplace.json`의 `version`이 바뀔 때만 새 버전을 받는다. 릴리스 준비 PR을 만들 때 CI가 `npm run version-packages`로 `package.json` 버전을 이 파일에 복사하고, `tests/check-release.sh`가 두 값이 같은지 검사한다.

버전 관리는 [changesets](https://github.com/changesets/changesets), 릴리스는 GitHub Actions가 담당한다.

1. 킷을 수정한다
2. `npx changeset` — 변경 요약을 쓰고 patch/minor를 고른다 (`.changeset/*.md` 생성됨)
3. main에 푸시 → CI가 **"chore: 버전 릴리스 준비" PR**을 생성/갱신한다 (쌓인 changeset = 업데이트 리스트가 CHANGELOG.md로 누적)
4. 그 PR을 머지 → CI가 `vX.Y.Z` GitHub Release를 만들고 `ai-session-kit-cli-vX.Y.Z.zip`, `ai-session-kit-app-vX.Y.Z.zip`을 첨부한다

친구에게는 Release 페이지의 zip 링크를 주면 된다.

로컬에서 확인용 빌드는 여전히 가능하다:

```bash
bash build.sh              # 저장소 안 dist/에 cli/, app/ 생성
bash build.sh /tmp/output  # 원하는 출력 폴더 지정
bash tests/check-release.sh
```

`tests/check-release.sh` 실행에는 Bash, `jq`, Python 3가 필요합니다. macOS에 `jq`가 없다면 `brew install jq`로 설치할 수 있습니다. Python 3는 이 배포 검증과 vault lint에 필요하지만, 배포된 킷의 기록·복원 기능 자체는 Python 없이도 동작합니다.

GitHub Actions는 Ubuntu, macOS의 시스템 `/bin/bash`, native Windows를 각각 검증합니다. Windows job은 `windows-latest`에서 Windows PowerShell 5.1로 실행하며, 세 환경이 모두 통과한 `main` 푸시만 릴리스를 진행합니다.

`build.sh`는 자신이 만든 marker가 있는 `cli/`, `app/`만 교체합니다. 같은 이름의 일반 폴더나 symlink가 있으면 내용을 건드리지 않고 실패합니다.

## 수정 규칙

- 킷 본체 수정은 항상 **이 폴더에서만** 한다. `cli/`, `app/`은 build.sh가 덮어쓰는 산출물이라 직접 고치면 다음 빌드 때 사라진다.
- 대상별 안내 문구는 `readmes/`의 해당 README만 고친다.
- 수정을 main에 올리기 전에 `npx changeset`으로 변경 기록을 남긴다 (사용자에게 보이는 변경이 없으면 생략 가능 — 그 경우 릴리스도 생기지 않는다).
