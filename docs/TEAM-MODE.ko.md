**한국어** · **[English](TEAM-MODE.md)**

[← README으로 돌아가기](../README.ko.md)

# TMUX 팀 모드

> *위키독스 ["클로드 코드(Claude Code) 멀티에이전트 팀 자동화 완성 가이드"](https://wikidocs.net/book/19736)(Allen)에서 아이디어를 가져왔습니다 — Claude Code + tmux + Remote Control로 구성하는 지속형 AI 팀.*

## 왜 필요한가

`agents/`에 있는 11개 에이전트는 Claude Code의 네이티브 **Task 도구** 중심으로 설계되어 있습니다. orchestrator가 `planner`, `implementer`, `reviewer` 등을 서브 에이전트로 호출하고, 각 호출은 그 턴에만 유효합니다. 하나의 작업 안에서는 훌륭하지만 한계가 있습니다 — 모든 서브 에이전트는 일시적입니다. 세션을 닫으면 역할도 사라지고, 밤새 돌려놓고 다음날 확인할 수 있는 `reviewer`는 존재하지 않습니다.

팀 모드는 같은 아이디어를 반대 방향으로 적용한 것입니다. orchestrator 하나가 단명하는 전문가들을 호출하는 대신, 각 역할이 **자신만의 tmux 파인에서 독립적으로 오래 실행되는 `claude` 프로세스**를 갖습니다. 각 파인은 대응하는 `agents/NN-<role>.md` 파일을 그대로 자신의 `CLAUDE.md`로 삼습니다. 파인이 살아있는 한 역할도 유지됩니다.

| | 네이티브 에이전트 (`agents/*.md`, Task 도구) | TMUX 팀 모드 |
|---|---|---|
| 생명주기 | 한 번 호출, 세션 종료 시 소멸 | 며칠씩 지속 |
| 컨텍스트 | 호출마다 격리되어 실행되고 결과만 orchestrator에게 반환 — 호출이 끝나면 사라짐 | 파인마다 격리되고, 그 파인의 프로세스가 살아있는 한 계속 유지됨 |
| 비용 | 그 호출 한 번에 한정 | 상시 파인을 실제로 얼마나 쓰느냐에 비례 — 단지 켜놨다고 느는 건 아님 |
| 적합한 상황 | 한 작업 안에서의 일회성 병렬 처리 | 여러 세션에 걸치는 프로젝트의 상시 역할 |
| 원격 제어 | 해당 없음 | 어떤 파인이든 Claude 모바일 앱으로 지휘 가능 |

기본값은 네이티브 에이전트입니다. 프로젝트가 커져서 `reviewer`나 `tester`를 매번 재호출하는 대신 상시 대기시키고 싶을 때 팀 모드를 쓰세요.

## 빠른 시작

```bash
bash scripts/setup-team-tmux.sh
# 역할이나 세션 이름을 직접 지정할 수도 있습니다:
TEAM_ROLES="orchestrator planner implementer reviewer tester" \
  SESSION=myteam bash scripts/setup-team-tmux.sh
```

스크립트가 하는 일:
1. `tmux`와 `claude`가 설치되어 있는지 확인합니다.
2. 역할마다 `agents/NN-<role>.md`를 `.claude-team/<role>/CLAUDE.md`로 복사합니다(YAML 프런트매터는 제거하고 역할 지침만 남김).
3. `claude-team`(또는 `$SESSION`) 세션에 역할당 파인을 하나씩 열어 해당 역할 디렉터리로 `cd`한 뒤 `claude`를 실행합니다.
4. 파인을 타일 형태로 정렬하고 세션에 접속합니다.

기본 구성은 `orchestrator planner implementer reviewer` — 핵심 위임 루프에 해당하는 4개 역할입니다. `agents/NN-<role>.md`가 존재하는 이름이면 `TEAM_ROLES`에 자유롭게 추가할 수 있습니다(예: `tester`, `security-auditor`, `database-expert`).

## 팀에 지시 내리기

세션 밖에서:

```bash
tmux send-keys -t claude-team:team.1 "OAuth 엔드포인트 구현해줘" C-m
tmux capture-pane -t claude-team:team.1 -p | tail -40
```

또는 그냥 `tmux attach -t claude-team`으로 접속해서 각 파인에 직접 말을 걸어도 됩니다. 일반 Claude Code 세션과 똑같이 대화하면 됩니다.

## 원격 제어 (모바일)

각 파인은 평범하게 오래 실행되는 `claude` 세션일 뿐이라, 이 레포가 따로 뭘 하지 않아도 Claude Code 기본 제공 Remote Control이 그대로 동작합니다 — 다른 세션에서와 똑같이 해당 파인 안에서 활성화하면 됩니다(OAuth 로그인 필요, API 키 인증으로는 지원되지 않음). 연결되면 자리를 비운 사이에도 해당 역할에 지시를 보내고 도구 실행을 승인할 수 있습니다.

## 알려진 한계

- **역할 N개 = 상시 세션 N개.** 파인을 켜놓고 아무것도 안 시킨다고 토큰 비용이 쌓이는 건 아닙니다 — 비용은 그 파인의 `claude`가 실제로 일을 하거나(또는 스스로 API를 호출하는 백그라운드 기능이 돌 때만) 발생합니다. 다만 파인 N개는 그만큼의 터미널·프로세스 자원을 차지하고, 켜둔 걸 잊어버리기도 N배 쉬워집니다. 기본 4개 역할로 시작하고, 프로젝트가 상시 역할을 필요로 할 때만 늘리세요.
- `claude-cost` / `claude-handoff`는 현재 세션 단위로만 추적하며, 팀 전체를 합산해서 보여주는 기능은 아직 없습니다.
- 세션 생존은 tmux 서버가 살아있는지에 달려 있습니다. SSH 연결이 끊기거나 tmux 서버가 죽었을 때 자동 재연결이 필요하다면, 위에서 링크한 위키독스 가이드의 문제해결 장이 정확히 이 부분을 다루고 있습니다 — 이 레포에는 아직 자동화되어 있지 않습니다.
