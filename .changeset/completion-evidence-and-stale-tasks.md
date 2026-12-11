---
"ai-session-kit": minor
---

태스크의 완료 여부를 파일명·폴더·`status`·체크박스가 아니라 본문의 최신 결정과 검증 결과로 판단하도록 `kb-routing`에 「완료 판정 근거」를 추가하고, session-start·session-end·weekly-summary·monthly-summary가 이 규칙을 따릅니다. session-end는 상태가 바뀐 태스크를 각각 갱신하고, lint 전에 저장한 기록의 본문과 상태가 맞는지 다시 읽어 확인합니다. vault lint는 마지막 작업일(`work-dates`, 없으면 `start`)이 2주 넘게 지난 in-progress 태스크를 `⚠ stale` 경고로 알립니다. 경고는 exit code와 세션 시작 요약에 영향을 주지 않습니다. weekly-summary는 같은 기준으로 방치 태스크를 고르고, 2주 연속 남은 건은 재개·보류·완료·중단 중 결정을 요청합니다.
