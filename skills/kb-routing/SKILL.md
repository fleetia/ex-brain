---
name: kb-routing
description: 설정된 지식 vault에 Markdown 문서를 생성·이동·정리·폐기할 때 존 라우팅, frontmatter, INDEX 갱신 규칙을 적용한다.
---

# 지식 라우팅

지식 vault(`~/KnowledgeBase`)에 문서를 추가하거나 옮길 때마다 이 skill을 따른다.

## Vault 위치

이 kit의 skill이 말하는 지식 vault는 다음 순서로 정한다.

1. 위 경로에 폴더가 있으면 그 폴더다. setup.sh 또는 setup.ps1로 설치했다면 이 경로는 설치할 때 정한 vault로 이미 바뀌어 있다.
2. 그 폴더가 없으면(Claude 앱에서 plugin으로 설치한 경우 등) 지금 작업 중인 폴더를 본다. Cowork에서 고른 폴더나 현재 작업 폴더에 `00.memory/`가 있으면 그 폴더를, 바로 아래에 `KnowledgeBase/`가 있으면 그 폴더를 vault로 쓴다.
3. 둘 다 없으면 vault를 새로 만들지, 어느 폴더에 만들지 사용자에게 한 번 묻는다. 동의하면 이 plugin의 `${CLAUDE_PLUGIN_ROOT}/vault-template/` 구조를 그 폴더에 복사해 만든다. 이미 있는 파일은 덮어쓰지 않는다.
4. 사용자가 고른 폴더가 없고 대화가 끝나면 지워지는 임시 공간뿐이면(claude.ai 채팅의 코드 실행 환경 등) vault를 만들거나 기록을 저장하지 않는다. session-end는 남길 기록을 Markdown으로 보여 주고, Claude 데스크톱 앱의 Cowork에서 vault로 쓸 폴더를 고른 뒤 다시 정리를 요청하면 파일로 저장된다고 안내한다. session-start와 kb-lookup은 vault 없이 진행한다.

## Core Rules

1. **미래의 조회 의도로 분류한다.** "나중에 어떤 질문으로 이 문서를 찾게 될까?"를 기준으로 두지, 만든 날짜나 만든 계기로 분류하지 않는다.
2. **활성 지식은 정확히 한 곳에만 둔다.** 같은 내용을 두 존에 복사하지 않는다.
3. **대체된 문서는 지우지 않는다.** frontmatter를 `status: archived`로 바꾸고 문서 상단에 대체 문서 링크를 남긴다. INDEX의 `Archived` 섹션으로 옮기고, 활성 wiki 문서가 이 파일을 가리키던 링크는 대체 문서로 바꿔 현재 지식과 분리한다. 과거 작업 맥락을 보존하는 `00.memory/` 링크는 그대로 둘 수 있다. 삭제는 사용자가 명시적으로 요청할 때만.
4. **이동하면 링크를 고친다.** 파일을 옮기기 전에 `00.memory/`, `10.notes/`, `20.work/`에서 파일명을 grep해서 이 파일을 가리키는 링크를 먼저 고치고, 해당 존 INDEX를 갱신한다. `90.private/`는 사용자가 명시적으로 요청한 경우에만 확인한다.
5. **파일명에 사람 이름을 넣지 않는다.** SessionStart hook은 파일명을 자동 주입하지 않지만, 사용자가 기록을 찾거나 공유할 때 검색 결과로 보일 수 있다.
6. **문서 하나를 추가할 때는 그 존의 INDEX만 갱신한다.** 사용자가 재정비를 요청하지 않는 한 다른 폴더·INDEX를 대량 생성하거나 고치지 않는다.

## Zone Contract

존 타입에 따라 의무가 다르다. wiki존 규칙(INDEX 갱신, 고아 문서 검사)을 log존에 적용하지 않는다.

| 존 타입 | 폴더 | 규칙 |
|---|---|---|
| wiki | `10.notes/` `20.work/` | INDEX.md 필수, 추가·이동 시마다 갱신. frontmatter 필수. 활성 문서는 `문서`, archived 문서는 `Archived` 섹션에서 도달 가능해야 함 |
| log | `00.memory/` | 시간순 기록. 날짜 접두 파일명이 곧 인덱스. INDEX 의무 없음, 링크 안 걸린 문서가 정상 |
| private | `90.private/` | 사용자가 명시적으로 요청하지 않으면 읽지도 인용하지도 않는다 |
| legacy infra | `_kit/` | 구버전 설치 잔여물. 기본 검색·실행·수정 대상이 아니며 지식 라우팅에도 사용하지 않음 |

## Routing Map

| 목적지 | 이런 것 |
|---|---|
| `10.notes/` | 개인 배움, 리서치 기록, 도구·방법 비교, 아이디어, 어디서든 통하는 일반 지식, 생활 계획과 정보(이사, 여행, 세금, 구매 비교, 취미) |
| `20.work/` | 회사·프로젝트에 묶인 지식: 결정과 근거, 프로젝트 히스토리, 팀 프로세스, 내부 시스템 설명 |

**Tie-breaker**: 회사 제품·프로젝트·팀에 묶인 지식은 리서치 형태라도 `20.work/`, 일반 지식은 회사 일에 쓰였더라도 `10.notes/`.

건강, 돈, 가족처럼 다른 사람에게 보이면 안 되는 개인 기록은 사용자가 원할 때만 `90.private/`에 둔다. 이 폴더는 kb-lookup 검색에서 빠지므로, 다음에 AI가 찾아 써야 하는 생활 기록은 `10.notes/`에 둔다.

## Frontmatter

새 문서에는 다음을 포함한다:

```yaml
---
title:
date: YYYY-MM-DD
tags: []
status: active
---
```

- `status`: `active`(현재 유효) | `archived`(대체됨·더 이상 유효하지 않음). `archived`는 기본 조회에서 제외하고 역사 확인 요청에만 사용한다.
- 특정 codebase에 종속된 `20.work` 문서는 [project identity 규칙](references/project-identity.md)을 읽고 canonical `project`를 quoted string으로 추가한다. 여러 project에 공통으로 적용되는 팀 프로세스·일반 지식에는 억지로 추가하지 않는다.
- 태스크 파일(`00.memory/tasks/`)은 session-end skill의 별도 스키마(`status: todo | in-progress | done | cancelled`)를 따른다. code·config를 다룬 개발 태스크의 source snapshot도 그 skill의 `source-revision`·`working-copy-state`·`## 작업 사본` 규칙을 따른다. `cancelled`는 완료가 아니라 사용자가 중단을 확정한 일이다. 폴더 위치와 status는 일치해야 한다.

## 완료 판정 근거

태스크의 상태를 요약하거나 `done/`·`cancelled/`로 옮길 때 session-start, session-end, weekly-summary, monthly-summary가 모두 이 규칙을 따른다.

- 파일명, 제목, 폴더, frontmatter `status`, 체크박스는 후보를 찾고 상태를 요약하는 단서일 뿐이다. 어느 것도 혼자서 완료나 미수행을 증명하지 않는다.
- 완료를 판정하거나 기록을 옮기기 전에 본문의 최신 결정, `## 검증`의 실행 결과, 사용자의 완료·수용 발언, 연결된 후속 기록을 읽는다. 원래 세션을 볼 수 없다는 사실은 작업이 없었다는 증거가 아니다.
- 근거의 범위를 넓히거나 줄이지 않는다. 사용자가 알고 받아들인 생략은 요구사항을 닫지만 검증 통과로 바꿔 적지 않는다. 나중에 생긴 조건은 별도 후속 작업이며 이미 끝난 조건을 다시 열지 않는다.
- 판정이 바뀌면 요약, `status`, 폴더, 그 파일을 가리키는 링크를 함께 고친다. 배치를 정하려고 test를 새로 실행하지 않는다. 근거가 부족하면 해당 조건만 미확인으로 남긴다.

## Link Convention

- 문서 간 링크는 **vault 루트 기준 상대경로**로 쓴다: `](20.work/프로젝트-결정기록.md)`. 파일 위치 기준 `../` 경로를 쓰지 않는다.
- 링크 규칙이 하나면 검색과 이동이 단순해진다. 주 독자는 사람보다 LLM이라는 전제.
