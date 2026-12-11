---
"ai-session-kit": minor
---

Claude 앱(Customize > Plugins)과 Claude Code에서 `fleetia/ex-brain`을 plugin marketplace로 추가해 터미널 없이 설치하고 자동 업데이트를 받을 수 있게 합니다. 일상·업무 공용 `ex-brain`(기록·복원·검색·요약·글쓰기 9개 skill)과 개발 전용 `ex-brain-dev`(4개 skill)로 나눴습니다. vault가 `~/KnowledgeBase`에 없으면 현재 작업 폴더에서 찾거나 사용자 확인 뒤 새로 만들고, 파일을 남길 수 없는 채팅에서는 기록을 화면에만 보여 줍니다. 이사·여행·세금 같은 생활 일은 project·code state 없이 기록하고 제목으로 이어갑니다. 릴리스 때 marketplace version을 package.json 버전과 맞춥니다.
