<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/icon-dark.svg">
  <img src=".github/assets/icon.svg" alt="AI Session Kit" width="64" height="64">
</picture>

# ex-brain 기록 킷

Claude에게 일을 맡기다 대화를 닫아도, 다음에 **"이어서 하자"** 한마디로 하던 일을 이어 가게 해 주는 도구입니다. 이사 준비, 여행 계획, 보고서처럼 한 번에 끝나지 않는 일에 씁니다.

AI를 처음 써 봐도 괜찮습니다. 아래 세 단계만 하면 됩니다. 일마다 기록을 남겨 두고 쓰려면 [Cowork나 Codex](#기록을-남기며-쓰려면)에서 쓰기를 권합니다.

## 처음이라면 이것만 하세요

1. [claude.ai](https://claude.ai)에 로그인합니다. 계정이 없으면 만듭니다.
2. **Customize > Plugins**에서 **Add > Add marketplace**를 누르고 `fleetia/ex-brain`을 입력한 뒤, **ex-brain 기록 킷** 하나만 추가합니다. 개발 도우미는 지금은 건너뛰세요.
3. 새 대화를 열고 이렇게 보내 보세요.

   > 튜토리얼 해줘

   AI가 3단계 연습을 같이 해 줍니다. 작은 일 하나를 같이 하고, "정리해줘"로 적어 두고, "이어서 하자"로 다시 꺼내 보는 것까지 5분이면 끝납니다.

그다음은 친구에게 부탁하듯 평소 말로 쓰면 됩니다. 외울 말은 두 개뿐입니다.

- 하던 일을 적어 둘 때: **"정리해줘"**
- 다시 꺼낼 때: **"이사 준비 이어서 하자"**처럼 일 이름과 함께

대화창은 지금 것 하나를 계속 써도 됩니다. 여러 일을 한 대화에서 해도 일마다 따로 적어 두고, 이름만 말하면 그 일을 찾아 이어 갑니다.

## 기록을 남기며 쓰려면

웹 채팅에서는 기록을 따로 저장하지 않습니다. 대화가 바뀌어도 기억할 것은 Claude의 메모리에 맡기니, 메모를 복사해 둘 필요는 없어요. 다만 메모리는 일마다 정한 것과 남은 일을 빠짐없이 적어 두지는 않습니다.

일마다 기록을 남기고 "○○ 이어서 하자"로 그 일을 정확히 다시 꺼내 쓰려면 둘 중 하나에서 쓰세요.

- **Claude 데스크톱 앱의 Cowork**: Pro 이상 유료 요금제에서 쓸 수 있습니다. 기록을 남길 폴더 하나를 고르면, 처음 "정리해줘"라고 할 때 그 폴더에 남길지 한 번 묻습니다.
- **Codex**: [터미널로 설치하기](readmes/README-cli.md)의 설치 스크립트로 넣습니다. 기록이 내 컴퓨터 폴더에 남습니다.

새 버전을 자동으로 받으려면 **Customize > Plugins**에서 추가한 `fleetia/ex-brain` 마켓플레이스의 **Sync automatically**를 켜 두세요.

회사 컴퓨터에서는 회사가 허용한 AI 도구인지 먼저 확인하세요.

## 더 알아보기

- [자세한 사용 안내](readmes/README-app.md): 회사 업무·개발에 쓰는 법, 자동 업데이트, 자주 묻는 질문
- [터미널로 설치하기](readmes/README-cli.md): Claude Code·Codex 사용자용
- [기여·배포 안내](CONTRIBUTING.md): 킷을 고치거나 릴리스하는 사람용

## Claude Code에서 설치하기

```
/plugin install ex-brain --marketplace fleetia/ex-brain
```

앱이나 웹사이트도 만든다면 개발 도우미를 추가합니다.

```
/plugin install ex-brain-dev --marketplace fleetia/ex-brain
```

`/plugin`의 **Marketplaces**에서 `fleetia-ex-brain`의 auto-update를 켜면 새 버전을 자동으로 받습니다.
