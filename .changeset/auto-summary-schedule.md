---
"ai-session-kit": minor
---

macOS·Linux setup에 주간·월간 자동 요약을 옵트인으로 추가합니다. `--auto-summary`로 켜면 launchd·systemd·cron이 한 시간마다 지난주·지난달 요약이 있는지 확인하고, 없으면 설치된 `claude` 또는 `codex` CLI로 무인 실행해 만듭니다. 무인 실행은 사용자에게 묻지 않고 태스크 파일을 옮기거나 고치지 않으며, 결정이 필요한 항목은 요약에 `결정 필요:`로 남깁니다. CLI를 찾지 못하면 새 세션 시작 때 요약을 한 번 제안합니다. uninstall은 스케줄러 등록과 자동 요약 상태를 함께 지웁니다.
