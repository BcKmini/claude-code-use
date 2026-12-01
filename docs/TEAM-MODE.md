[← Back to README](../README.md)

**[한국어](TEAM-MODE.ko.md)** · **English**

# TMUX Team Mode

> *Inspired by the WikiDocs guide: ["클로드 코드(Claude Code) 멀티에이전트 팀 자동화 완성 가이드"](https://wikidocs.net/book/19736) (Allen) — persistent AI teams built from Claude Code + tmux + Remote Control.*

## Why this exists

The 11 agents in `agents/` are designed around Claude Code's native **Task tool**: the orchestrator calls `planner`, `implementer`, `reviewer`, etc. as sub-agents, and each call is scoped to one turn. That's great for a single task, but it has a ceiling — every sub-agent is ephemeral. Close the session and the role is gone; there's no `reviewer` you can leave running overnight and check back in on.

Team Mode is the other end of the same idea: instead of one orchestrator calling short-lived specialists, each role gets its **own long-lived `claude` process in its own tmux pane**, seeded with the matching `agents/NN-<role>.md` file as its `CLAUDE.md`. The role persists for as long as the pane does.

| | Native agents (`agents/*.md` via Task tool) | TMUX Team Mode |
|---|---|---|
| Lifetime | One call, dies with the session | Persists across days |
| Context | Isolated per call; only the result is returned to the orchestrator, then it's gone | Isolated per pane, and kept alive for as long as that pane's process runs |
| Cost | Scoped to the one call that invoked it | Scales with how much each standing pane is actually used, not with just being open |
| Best for | A one-off burst of parallel work inside a single task | Standing roles on a project that spans many sessions |
| Remote control | N/A | Any pane can be driven from the Claude mobile app |

Use native agents by default. Reach for Team Mode when a project is big enough that you want `reviewer` or `tester` to be a standing presence rather than something you re-invoke every time.

## Quick start

```bash
bash scripts/setup-team-tmux.sh
# or pick your own roster / session name:
TEAM_ROLES="orchestrator planner implementer reviewer tester" \
  SESSION=myteam bash scripts/setup-team-tmux.sh
```

What it does:
1. Validates `tmux` and `claude` are installed.
2. For each role, copies `agents/NN-<role>.md` into `.claude-team/<role>/CLAUDE.md` (frontmatter stripped — just the role instructions).
3. Opens one tmux pane per role in session `claude-team` (or `$SESSION`), `cd`'d into that role's directory, and starts `claude` in it.
4. Tiles the panes and attaches you to the session.

Default roster is `orchestrator planner implementer reviewer` — the four roles in the core delegation loop. Any name with a matching `agents/NN-<role>.md` file works in `TEAM_ROLES` (e.g. `tester`, `security-auditor`, `database-expert`).

## Driving the team

From outside the session:

```bash
tmux send-keys -t claude-team:team.1 "implement the OAuth endpoint" C-m
tmux capture-pane -t claude-team:team.1 -p | tail -40
```

Or just `tmux attach -t claude-team` and talk to each pane directly, the same way you'd talk to a single Claude Code session.

## Remote control (mobile)

Each pane is nothing more than a regular long-running `claude` session, so Claude Code's built-in Remote Control works on it without anything extra from this repo — enable it from inside that pane exactly as you would for any other session (requires OAuth login; API-key auth doesn't support it). Once connected, you can send instructions and approve tool calls for that role from the Claude mobile app while you're away from the keyboard.

## Known limitations

- **N roles = N standing sessions.** Keeping a pane open and idle doesn't burn tokens by itself — cost only shows up when that pane's `claude` actually does work (or runs a background feature that calls the API on its own). But N live processes is still N times the terminal/process footprint, and N times the surface area for someone to forget is running. Start with the 4-role default and only add more when the project needs them continuously.
- `claude-cost` / `claude-handoff` currently track per-session, not per-team — there's no aggregated view across panes yet.
- Session survival depends on tmux staying up. If you need auto-reconnect after an SSH drop or crashed tmux server, that's exactly the gap the WikiDocs guide linked above covers in its troubleshooting chapter — nothing in this repo automates it yet.
