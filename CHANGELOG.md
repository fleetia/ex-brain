# ai-session-kit

## 0.6.0

### Minor Changes

- 2a816bb: 할 일에 선택 기한을 기록하고, 새 대화에서 기한이 지났거나 3일 안에 마감하는 일을 현재 프로젝트에 맞게 한 번 알려 줍니다.

## 0.5.1

### Patch Changes

- 8542a58: README와 앱 사용자 안내가 Claude만 다루고, 등록되지 않은 마켓플레이스 추가를 주된 설치법으로 안내하던 문제를 고칩니다. 첫 화면의 세 단계는 Claude Code와 Codex 사용자 모두를 위한 안내로 바꿨습니다. 쓸 AI(Claude Code나 Codex)를 고르고, 최신 릴리스의 zip을 받아 setup 스크립트로 설치한 뒤, "튜토리얼 해줘"로 연습합니다. 자동 업데이트 안내는 setup 설치의 하루 한 번 새 버전 알림과 "업데이트해줘"에 맞췄고, 마켓플레이스·Sync automatically·Cowork 안내와 plugin 설치 비교표를 뺐습니다. 기록을 남기려면 무엇을 쓰면 되는지 알려 주는 skill 문구도 Claude Code나 Codex로 바꿨습니다.

## 0.5.0

### Minor Changes

- cefef0e: AI를 처음 쓰는 사람이 부담 없이 시작하도록 첫 경험을 바꿉니다. README 첫 화면을 세 단계 시작 안내로 줄이고 개발·배포 내용은 CONTRIBUTING.md로 옮겼으며, 앱 사용자 안내 맨 앞에도 같은 시작 안내를 넣었습니다. "튜토리얼 해줘"라고 하면 작은 일 하나를 같이 하고, "정리해줘"로 남기고, 새 대화에서 "이어서 하자"로 다시 여는 3단계 연습을 진행합니다. "처음 써 봐", "뭐부터 하면 돼?"라고 하면 session-start가 다섯 줄 안팎의 첫 안내(해 볼 만한 부탁 세 가지, 외울 말 두 개)를 한 뒤 연습을 제안합니다. 모든 skill이 vault·frontmatter·skill 이름 같은 내부 용어 대신 평소 말을 쓰고, 기록 폴더를 만들지는 새 작업을 시작할 때가 아니라 처음 저장할 때만 권장안과 함께 묻습니다. 생활·업무 일의 이어가기 요약과 정리 완료 안내를 짧은 평소 말로 바꿨고, 파일을 남길 수 없는 웹 채팅에서는 메모를 복사하라고 하지 않고 대화 사이의 기억을 Claude 메모리에 맡기며, 일마다 기록을 남기려면 Cowork(유료 요금제)나 Codex에서 쓰도록 권합니다. vault 예시 기록을 개발 작업에서 이사 준비로 바꾸고, plugin 설명에 처음이라면 기록 킷 하나만 추가하면 된다고 적었습니다. 새 대화를 열지 않고 대화창 하나를 계속 쓰는 사람도 쓸 수 있게, "정리해줘"는 대화를 끝내는 말이 아니라 하던 일을 적어 두는 말로 안내하고, 같은 대화에서 다른 일로 넘어가면 앞의 일을 적어 둘지 일마다 한 번 묻고, 일마다 따로 기록하며, "○○ 이어서 하자"처럼 일 이름으로 기록을 찾습니다.

## 0.4.0

### Minor Changes

- c402913: macOS·Linux setup에 주간·월간 자동 요약을 옵트인으로 추가합니다. `--auto-summary`로 켜면 launchd·systemd·cron이 한 시간마다 지난주·지난달 요약이 있는지 확인하고, 없으면 설치된 `claude` 또는 `codex` CLI로 무인 실행해 만듭니다. 무인 실행은 사용자에게 묻지 않고 태스크 파일을 옮기거나 고치지 않으며, 결정이 필요한 항목은 요약에 `결정 필요:`로 남깁니다. CLI를 찾지 못하면 새 세션 시작 때 요약을 한 번 제안합니다. uninstall은 스케줄러 등록과 자동 요약 상태를 함께 지웁니다.
- b841500: 태스크의 완료 여부를 파일명·폴더·`status`·체크박스가 아니라 본문의 최신 결정과 검증 결과로 판단하도록 `kb-routing`에 「완료 판정 근거」를 추가하고, session-start·session-end·weekly-summary·monthly-summary가 이 규칙을 따릅니다. session-end는 상태가 바뀐 태스크를 각각 갱신하고, lint 전에 저장한 기록의 본문과 상태가 맞는지 다시 읽어 확인합니다. vault lint는 마지막 작업일(`work-dates`, 없으면 `start`)이 2주 넘게 지난 in-progress 태스크를 `⚠ stale` 경고로 알립니다. 경고는 exit code와 세션 시작 요약에 영향을 주지 않습니다. weekly-summary는 같은 기준으로 방치 태스크를 고르고, 2주 연속 남은 건은 재개·보류·완료·중단 중 결정을 요청합니다.
- ed9153f: Claude 앱(Customize > Plugins)과 Claude Code에서 `fleetia/ex-brain`을 plugin marketplace로 추가해 터미널 없이 설치하고 자동 업데이트를 받을 수 있게 합니다. 일상·업무 공용 `ex-brain`(기록·복원·검색·요약·글쓰기 9개 skill)과 개발 전용 `ex-brain-dev`(4개 skill)로 나눴습니다. vault가 `~/KnowledgeBase`에 없으면 현재 작업 폴더에서 찾거나 사용자 확인 뒤 새로 만들고, 파일을 남길 수 없는 채팅에서는 기록을 화면에만 보여 줍니다. 이사·여행·세금 같은 생활 일은 project·code state 없이 기록하고 제목으로 이어갑니다. 릴리스 때 marketplace version을 package.json 버전과 맞춥니다.
- 3f931fa: 회사원의 일상 업무를 돕는 `guided-work` skill을 기록 킷에 추가합니다. 보고서·메일 초안과 회의 메모 정리를 돕고, 초안과 실제 발송을 구분하며, 메일 발송·일정 생성처럼 밖으로 나가는 일은 승인 뒤에만 합니다. 선택 문서인 `20.work/내-업무.md`에 직무·양식·말투·회사가 금지한 정보를 적어 두면 결과물에 반영합니다. session-end·session-start는 code 없는 업무 일을 기록하고 회신 대기·결정 필요 항목을 먼저 보여 주며, weekly-summary는 요청하면 팀 공유용 주간 보고 초안을 만듭니다. kb-routing에 plugin 설치에서도 지킬 민감정보 규칙을 넣었습니다.
- 3f931fa: vault 쓰기 전 민감정보 검사를 두 단계로 나눕니다. 비밀번호·API key 같은 비밀값과 DB 접속 주소는 지금처럼 막고, 주민등록번호와 4자리씩 나눠 쓴 유효한 카드번호도 새로 막습니다. 반면 업무 기록에 흔한 이메일·전화번호·IP 주소는 쓰기를 막지 않고 경고만 보여 줍니다. 날짜 형식이 아닌 6-7자리 번호, 가린 주민등록번호, Luhn 검사를 통과하지 못하는 16자리 숫자는 검사하지 않습니다.
- 3f931fa: `setup` 스크립트로 설치한 환경에서 세션을 시작할 때 하루 한 번 GitHub의 최신 버전 번호만 조용히 확인하는 기능을 추가했습니다. 새 버전이 있으면 AI가 대화 중에 한 번 알리고, "업데이트해줘"라고 말하면 동의를 받은 뒤 `update.sh`나 `update.ps1`로 `SHA256SUMS` 체크섬을 확인해 일치할 때만 기존 기록 폴더와 설정을 그대로 두고 업데이트합니다. 이때 사용자 기록이나 경로는 보내지 않으며, `--no-update-check`(Windows는 `-NoUpdateCheck`)로 `setup`을 다시 실행해 기능을 끌 수 있습니다. 이번 버전부터 들어가는 기능이므로 그 전 버전을 설치했다면 이번 한 번은 새 버전을 직접 받아 `setup`을 다시 실행해야 합니다.

## 0.3.0

### Minor Changes

- ec28e0c: 대화 응답이 사용자가 명시한 언어를 우선하고, 별도 지정이 없으면 현재 대화의 사용자 언어를 자동으로 따르도록 합니다. code·command·path 같은 기술 식별자, 기존 문서를 편집할 때의 원문 언어, vault의 canonical schema는 그대로 유지합니다.
- 4405a0c: 비개발자의 자연어 요청을 작은 local 구현과 검증까지 연결하는 `guided-development` skill을 추가합니다. 오류 추적용 `guided-debugging`, local 실행·미리보기용 `project-run-and-preview`, 완료 확인용 `change-verification`도 함께 제공합니다. 개발 기록은 canonical project와 source revision·working copy 상태를 함께 확인해 복원하며, 긴 작업이 안전한 checkpoint에 도달하면 동의 기반 session-end를 한 번 제안합니다. SessionStart hook은 project 확인 전에 문서 filename을 주입하지 않고 count만 안내합니다. README는 일회성 질문보다 여러 대화에 걸친 개발에서 이 킷이 필요한 이유와 실제 동작 범위를 먼저 설명합니다. state 도입 전 4개·7개·9개 skill 설치본도 새 구성으로 안전하게 업데이트합니다.

## 0.2.0

### Minor Changes

- ef3db76: Windows PowerShell 5.1용 설치·제거·hook과 native Windows CI 검증을 추가합니다.

## 0.1.0

### Minor Changes

- d2de031: 초기 구성 — 세션 기록·복원·조회 스킬(session-end/session-start/kb-lookup/kb-routing), 글쓰기 스킬(humanize-ko/cognitive-rhythm-writing/task-doc-writing), 주간·월간 요약(수동), vault lint, PII 스캔 훅, Claude/Codex 배선, cli·app 이원 배포

### Patch Changes

- 16e45ea: 기록 규칙 다듬기 — session-end에서 같은 주제 후보가 여럿이면 자동 선택하지 않고 확인, kb-lookup은 private 존을 수집 단계부터 제외, weekly-summary에 2주 이상 방치된 in-progress 태스크 정리 제안 추가
- 4412369: 설치·배포 안전성 보강 — 실행되는 skill·hook·lint를 sync vault 밖 local runtime으로 분리하고 installer 소유 symlink·hook만 갱신·제거하도록 변경, Codex SessionStart/PreToolUse hook 지원, symlink·filename·result-aware 쓰기 전 PII 검사와 secret-safe 결과, 안전한 dist 빌드와 PR artifact 검증, AGENTS.md·archived/cancelled lifecycle·vault lint 정합성 추가
