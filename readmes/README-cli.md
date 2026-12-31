# ex-brain 기록 킷 (터미널 설치)

AI에게 한 번 묻고 끝낸다면 이 킷은 필요 없습니다. Claude Code나 Codex로 여러 세션에 걸쳐 회사 업무나 개발 작업을 이어갈 때, **작업 규칙과 다음 세션용 인수인계 기록**을 함께 붙여 줍니다.

## 이런 일이 반복된다면 필요합니다

- 원하는 결과는 설명할 수 있지만 라이브러리나 아키텍처 선택에서 막힌다
- 에이전트가 "수정했습니다"라고 해도 제안·로컬 구현·검증·배포 중 어디까지 끝났는지 알기 어렵다
- 새 세션마다 지난 결정, 실패한 시도, 남은 일을 다시 설명한다
- 주간 보고·거래처 메일의 양식과 말투를 매번 다시 설명하고, 초안인지 보낸 것인지 헷갈린다

`guided-development` skill은 원하는 결과를 확인 가능한 동작 단위로 정리합니다. 구현 요청이면 기존 프로젝트 안에서 작게 고치고 관련 검증까지 마칩니다. 오류 추적은 `guided-debugging`, 로컬 실행과 미리보기는 `project-run-and-preview`, 완료 근거 확인은 `change-verification`이 맡습니다. 결과는 제안·구현·검증·전달 상태로 나눠 보여 줍니다.

`guided-work` skill은 문서·메일·주간 보고 초안과 회의 메모 정리를 돕습니다. 선택 문서 `20.work/내-업무.md`에 적은 양식·말투·금지 정보를 반영합니다. 결과는 초안·반영·확인·전달로 나누고, 메일 발송이나 일정 생성처럼 외부로 나가는 일은 승인 뒤에만 실행합니다.

채팅 기록이 남아도 새 세션이 이전 결정과 상태를 정확히 이어받지는 못합니다. SessionStart hook은 파일명 없이 진행 중 작업·최근 문서·기한이 지난 할 일·오늘부터 3일 뒤까지 마감하는 할 일의 개수만 전달합니다. AI는 현재 프로젝트를 확인한 뒤 해당하는 제목과 기한만 첫 응답에서 한 번 알려 줍니다. 코드 저장소에서 확인한 현재 프로젝트에 해당하는 일이 없으면 다른 할 일의 개수만 한 번 알립니다. 코드 저장소 밖에서는 프로젝트 지정이 없는 할 일만 알립니다. "이어서 하자"라고 말하면 `session-start` skill이 현재 프로젝트 기록을 찾아 읽습니다.

인수인계 기록에는 코드를 복사하지 않습니다. 같은 프로젝트가 여러 clone·worktree로 나뉠 수 있습니다. 그래서 개발 기록에는 기준 revision과 작업 트리 상태를 남기고, 재개 전에 현재 코드와 대조합니다. commit하지 않은 변경은 기록만으로 같은 작업본인지 확인할 수 없습니다. 원래 checkout이 맞는지 사용자가 확인하기 전에는 읽기 전용으로 멈춥니다.

## 어떻게 동작하나

```
제품 결과 중심 요청 ──▶ guided-development 작업 원칙
                         │
                         ├─ 구현 요청 ──▶ 기존 project 확인
                         │                └─ 작은 local 변경·관련 검증
                         └─ 상태 설명 ──▶ 제안·구현·검증·전달 구분

안전한 checkpoint ──▶ agent가 한 번 정리를 제안
직접 작업 마무리 ──▶ "세션 종료해줘"
                         │
                         └─▶ vault에 인수인계 기록
                              (결정·검증·미완료·과정 노트)

새 세션 시작 ──▶ 훅이 진행 중 작업·최근 문서·마감 할 일 개수만 자동 주입
                  │
                  ├─ "이어서 하자" ──▶ current project 기록과 live code state를 확인한 뒤 복원
                  └─ 새 작업 착수 전 ──▶ 과거 기록을 먼저 검색해서 반영
```

기록은 `~/KnowledgeBase`(이하 vault) 폴더에 일반 Markdown 파일로 쌓입니다. Obsidian 같은 노트 앱으로 열어도 되고 폴더째 두어도 괜찮습니다. 모든 세션이 자동 저장되지는 않습니다. 작업 단계가 쌓여 넘겨도 안전한 시점에 에이전트가 정리를 제안하고, 동의할 때만 기록합니다. 직접 마칠 때는 "세션 종료해줘"라고 말하면 됩니다.

## 구성물

**워크플로우 (기록·복원·조회)**

| 종류 | 이름 | 역할 |
| --- | --- | --- |
| 스킬 | `session-end` | 완료·미완료·과정 노트 기록 후 lint 실행 |
| 스킬 | `session-start` | 이전 기록을 읽어 작업 맥락 복원 |
| 스킬 | `kb-lookup` | 새 작업 전 과거 기록 검색 |
| 스킬 | `kb-routing` | 문서 폴더 배치와 인덱스 관리 규칙 |
| 스킬 | `guided-work` | 회사 업무 초안·회의 메모 정리, 발송 전 승인, 내 업무 프로필 반영 |
| 스킬 | `guided-development` | 원하는 결과를 로컬 구현·검증으로 잇고 쉬운 말로 설명 |
| 스킬 | `guided-debugging` | 오작동 재현 후 데이터·제어 흐름에서 근본 원인 추적 |
| 스킬 | `project-run-and-preview` | 프로젝트 고유 명령으로 로컬 실행 및 접근·종료 확인 |
| 스킬 | `change-verification` | 변경 위험에 맞는 근거 수집 후 확인·미확인·전달 구분 |
| 스킬 | `weekly-summary` / `monthly-summary` | 주간·월간 요약 생성(요청 시 또는 `--auto-summary` 자동 실행) |
| 스킬 | `quick-todo` | “금요일까지 세금계산서 보내기 할 일로 적어 둬” · “할 일 뭐 있어?” · “세금계산서 보내기 끝냈어” |
| | ↳ 기한 변경·중단 | “세금계산서 보내기 금요일로 미뤄” · “기한 없애 줘” · “안 하기로 했어” |
| 훅 | `session-context.sh` / `.ps1` | 세션 시작 시 파일명 없이 진행 중 작업·최근 문서 개수와 vault 상태 주입 |
| 훅 | `check-pii.sh` / `.ps1` | 쓰기 전 비밀값·DB 접속 주소·주민등록번호·카드번호 차단, 이메일·전화번호·IP 주소 경고 |
| 스크립트 | `kb_lint.py` | 깨진 링크·인덱스 누락·폴더-상태 불일치 검사 |
| 스크립트 | `update.sh` / `.ps1` | 최신 릴리스 zip을 받아 `SHA256SUMS`로 확인한 뒤 setup 재실행 |
| 템플릿 | `vault-template/` | 지식 폴더 초기 구조(기록 예시 1개 포함) |

**글쓰기 스킬** — 기록과 별개로 글쓰기 작업마다 Claude가 알아서 참고합니다.

| 이름 | 역할 |
| --- | --- |
| `humanize-ko` | 번역투·상투 표현·단조로운 리듬 개선(진단 스크립트 포함) |
| `cognitive-rhythm-writing` | 해설·블로그 글의 강약과 호흡 조절 |
| `task-doc-writing` | 전사 작업 문서를 체크리스트 대신 이해하기 쉬운 서술형으로 정리 |

스킬은 상황에 맞춰 참고하는 지침서이고, 훅은 세션 시작이나 파일 쓰기 직전에 도는 스크립트입니다. 설치 사본은 vault가 아니라 `~/.ai-session-kit/runtime/`에 둡니다. 동기화되는 Markdown이 로컬 실행 파일로 바로 이어지지 않게 분리한 것입니다.

세션 종료마다 lint가 깨진 링크와 빠진 인덱스를 고치고, 결과 요약 한 줄을 다음 세션 시작에 띄워 줍니다.

## 설치

macOS, Linux, native Windows를 지원합니다. Windows는 기본 Windows PowerShell 5.1 이상을 쓰며, Codex native Windows는 Windows 11을 권장합니다. Claude Code의 Bash 기능이 필요하면 Git for Windows를 추가하세요. 이 킷의 Windows hook은 PowerShell을 명시해 Git Bash 없이도 동작합니다. WSL은 별도 Linux 환경이므로 WSL 안에서 Bash 설치를 따로 실행합니다.

1. 이 폴더를 받아 원하는 위치에 둡니다.
2. 운영체제에 맞는 터미널에서 실행합니다.

   macOS·Linux·WSL:

   ```bash
   bash setup.sh
   ```

   native Windows PowerShell:

   ```powershell
   powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

   vault 경로를 바꾸려면 macOS·Linux는 `bash setup.sh "$HOME/Library/Mobile Documents/my-vault"`, Windows는 `powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1 -VaultPath "$HOME\Documents\my-vault"`처럼 지정합니다.

3. 새 세션을 엽니다. Claude Code는 바로 동작합니다. Codex는 `/hooks`에서 새 command hook이나 변경된 hook의 hash를 처음 한 번 검토하고 신뢰해야 실행됩니다.

여러 번 실행해도 안전합니다. 기존 vault에는 빠진 템플릿만 채우고 기존 문서는 보존합니다. 미수정 구버전 `AGENTS.md`·`CLAUDE.md`만 새 개인정보 규칙으로 교체하며 백업을 남깁니다. 다른 도구의 skill 연결·폴더와 충돌하면 기존 파일을 유지한 채 멈춥니다. 정상 JSON의 다른 hook도 그대로 둡니다.

Bash 버전은 JSON 병합과 민감정보 검사에 `jq`가 필요합니다(macOS: `brew install jq`). Windows PowerShell은 내장 JSON 기능을 써서 `jq`가 필요 없습니다.

스킬은 Claude Code의 `~/.claude/skills/`와 Codex의 `~/.agents/skills/`에 연결됩니다. Windows에서는 관리자 권한이 필요 없는 directory junction을 씁니다. 훅은 Claude Code의 `~/.claude/settings.json`과 Codex의 `~/.codex/hooks.json`에 등록됩니다. Codex에는 native 실행용 `commandWindows`도 함께 설정됩니다.

## 일상 사용법

외울 것은 하나뿐입니다. **원할 때 "세션 종료해줘"라고 말하면 됩니다.**

- **세션 종료**: "세션 종료해줘"라고 하면 오늘 한 일, 남은 일, 접은 시도까지 vault에 남습니다.
- **세션 시작**: 진행 중 작업과 마감 할 일 개수를 먼저 불러옵니다. "이어서 하자"라고 하면 현재 프로젝트 기록과 실제 코드 상태를 확인해 이어갑니다.
- **새 작업**: 별도 요청 없이 Claude가 과거 기록을 먼저 검색해 이전 결정과 리서치를 반영합니다.
- **개발 작업**: 원하는 결과를 일상어로 말합니다. 구현을 요청하면 기존 프로젝트를 확인해 요청 범위만 작게 고치고 검증합니다. push·deploy 같은 외부 변경은 따로 확인합니다.
- **세션 전환 제안**: 여러 단계가 쌓이고 코드 상태까지 안전하게 넘길 수 있을 때 에이전트가 정리를 제안합니다. 동의 전에는 vault에 쓰지 않습니다.
- **주간·월간 요약**: "주간 요약 만들어줘" / "월간 요약 만들어줘"로 요청하면 작업 기록을 모아 `00.memory/weekly/`, `00.memory/monthly/`에 만듭니다. macOS·Linux에서 `bash setup.sh --auto-summary`로 켜면 매시간 지난주·지난달 요약을 확인해 없을 때 `claude` CLI(없으면 `codex`)로 생성합니다(AI 사용량이 듭니다). 켠 직후 첫 확인이 돌고, 실패 시 6시간 간격으로 기간당 최대 3번 재시도합니다. CLI가 없거나 스케줄러 등록에 실패하면 새 세션에서 한 번 제안합니다. 끄려면 `--no-auto-summary`로 다시 실행하세요. Windows는 아직 지원하지 않습니다.

## vault 구조

```
KnowledgeBase/
├── CLAUDE.md          # Claude가 이 폴더를 읽는 법
├── AGENTS.md          # Codex가 이 폴더를 읽는 법
├── 00.memory/tasks/   # 세션 기록 — todo / in-progress / done / cancelled
├── 10.notes/          # 개인 배움·리서치 (INDEX.md로 관리)
├── 20.work/           # 회사·프로젝트 지식 (INDEX.md로 관리)
│   └── 내-업무.md     # 선택: 직무·양식·말투·회사가 금지한 정보
└── 90.private/        # 개인 기록 — AI가 요청 없이 읽지 않음
```

구버전 `vault/_kit/`은 자동 삭제하지 않지만, 새 hook과 skill symlink는 `~/.ai-session-kit/runtime/`만 씁니다.

`00.memory`는 일지라서 그대로 쌓입니다. `10.notes`와 `20.work`는 위키라서 문서가 추가될 때마다 `INDEX.md`가 함께 갱신되며, Claude가 `kb-routing` 규칙에 따라 알아서 관리합니다.

## FAQ

**Q. 기록을 매번 남겨야 하나요?**
아니요. 남길 내용이 없으면 그냥 닫아도 됩니다. 다음에 이어서 할 세션만 종료 기록을 남기면 됩니다.

**Q. 이미 Claude/Codex 설정에 다른 훅이 있어요.**
`setup.sh`와 `setup.ps1`은 기존 JSON을 백업한 뒤 이 킷의 handler만 추가·갱신합니다. 다른 handler는 그대로 둡니다. JSON이 깨져 있거나 Bash 환경에 `jq`가 없으면 기존 runtime·hook·skill 연결을 보존한 채 중단합니다. 문제를 고친 뒤 같은 명령을 다시 실행하세요.

**Q. 훅이 안 도는 것 같아요.**
직접 실행해 출력이 나오는지 확인하세요.

- macOS·Linux: `KB_VAULT="$HOME/KnowledgeBase" AI_SESSION_KIT_STATE_DIR="$HOME/.ai-session-kit" bash "$HOME/.ai-session-kit/runtime/hooks/session-context.sh"`
- Windows PowerShell: `& "$HOME\.ai-session-kit\runtime\hooks\session-context.ps1" -VaultPath "$HOME\KnowledgeBase" -StateDirectory "$HOME\.ai-session-kit"`

출력이 나오면 훅은 정상이고 설정 등록 문제입니다. 훅 변경은 새 세션부터 적용됩니다. Codex라면 `/hooks`도 확인하세요. 설치나 업데이트로 command hook이 바뀌면 새 hash를 다시 신뢰해야 합니다.

**Q. 백업은 어떻게 하나요?**
vault는 로컬 폴더이므로 노트북이 고장 나면 함께 사라집니다. ① vault에서 `git init` 뒤 주기적으로 commit해 private repo에 올리거나, ② 내 계정의 비공개 Dropbox·OneDrive·iCloud Drive 폴더에 vault를 두세요. 경로에 공백이 있으면 따옴표로 감싸면 됩니다. `AGENTS.md`와 `CLAUDE.md`는 에이전트 지침이므로 타인이 쓸 수 있는 공유 폴더나 public 저장소에는 두지 마세요. 동기화 전에 여러 컴퓨터에서 같은 파일을 동시에 고치는 일도 피하세요.

**Q. 업데이트는 어떻게 하나요?**
`setup` 스크립트로 설치하면 세션을 시작할 때 하루 한 번 GitHub에서 최신 버전 번호만 뒤에서 조용히 확인하고, 새 버전이 있으면 다음 세션 대화 중에 AI가 한 번 알립니다. 이때 사용자 기록이나 경로는 보내지 않으며, 회사망에서 막혀도 오류 없이 넘어갑니다. "업데이트해줘"라고 말하면 AI가 무엇을 받는지 설명하고 동의를 받은 뒤 macOS·Linux는 `~/.ai-session-kit/runtime/scripts/update.sh`, Windows는 `~\.ai-session-kit\runtime\scripts\update.ps1`을 실행합니다. 스크립트는 GitHub 릴리스의 zip과 `SHA256SUMS`를 `~/.ai-session-kit/updates/`에 받아 체크섬이 맞을 때만 기존 기록 폴더와 설정(자동 요약 등)을 그대로 두고 `setup`을 다시 실행하며, 맞지 않으면 설치하지 않습니다. 새 버전은 새 세션부터 적용됩니다. 자동 확인을 끄려면 `setup`을 macOS·Linux는 `bash setup.sh --no-update-check`, Windows는 `-NoUpdateCheck` 스위치로 다시 실행하면 되고, 다시 켤 때는 각각 `--update-check`와 `-UpdateCheck`를 씁니다.

**Q. 지우고 싶어요.**
macOS·Linux·WSL은 `bash uninstall.sh`, native Windows는 `powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1`을 실행하세요. 스킬 연결, 훅 등록, 자동 요약 예약이 제거됩니다. vault는 남으므로 필요 없으면 폴더째 지우면 됩니다.

**Q. lint가 뭘 하나요? 꼭 필요한가요?**
문서가 쌓이면 깨진 링크나 인덱스 누락이 생기기 쉽습니다. AI가 검색할 때 문서를 놓치지 않도록 세션 종료마다 자동 점검합니다. Python 3가 필요하지만, 없어도 기록과 복원은 정상 동작합니다.

**Q. 규칙을 바꾸고 싶어요.**
원본 폴더의 `skills/`를 수정한 뒤 운영체제에 맞는 `setup.sh`나 `setup.ps1`을 다시 실행하세요. `~/.ai-session-kit/runtime/`은 설치 시 덮어쓰는 사본이므로 직접 수정하지 않습니다. Claude에게 원본 폴더를 보여 주고 "session-end 스킬에 ○○ 섹션을 추가한 뒤 다시 설치해줘"라고 시켜도 됩니다.

**Q. 민감정보 차단이 뜨는데요?**
vault에 쓰려는 내용에 비밀번호·API key·token 같은 비밀값, DB 접속 주소, 주민등록번호, 4자리씩 끊어 쓴 카드번호(Luhn 검사 통과 값)가 있다는 뜻입니다. 주민등록번호는 앞 6자리가 날짜 형식일 때만 보며, 법인등록번호처럼 같은 형식의 번호도 막힐 수 있습니다. 값을 지우거나 `900101-1******`처럼 가리면 통과됩니다. 이메일·전화번호·IP 주소는 업무 기록에 흔해 막지 않고 경고만 띄웁니다. 남에게 보여 줄 기록이면 실명·연락처 대신 역할명("담당 디자이너", "고객 A")을 권합니다.

이 훅은 Claude의 `Write`/`Edit`와 Codex의 `apply_patch`처럼 지원되는 쓰기 도구의 파일명과 저장 결과를 살피는 보조 장치입니다. SessionStart는 현재 프로젝트를 확인하기 전까지 파일명 대신 개수만 표시합니다. shell redirect, 일부 MCP, 외부 편집기까지는 감시하지 않으며 secret 관리 도구를 대체하지 않습니다. 감지 결과에는 원문 secret을 다시 출력하지 않습니다.
