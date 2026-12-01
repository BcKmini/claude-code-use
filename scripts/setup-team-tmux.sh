#!/usr/bin/env bash
# setup-team-tmux.sh — Launch a persistent tmux "AI team": one long-lived
# `claude` process per role, each pinned to that role's agents/*.md as its
# own CLAUDE.md.
#
# Unlike the Task-tool subagents in this repo (ephemeral — they die with the
# orchestrator session that spawned them), these panes are standing team
# members you can check back into days later. Once Claude Code's Remote
# Control is enabled inside any pane, that role can also be driven from the
# Claude mobile app.
#
# Usage:
#   bash scripts/setup-team-tmux.sh                      # default 4-role team
#   TEAM_ROLES="orchestrator planner implementer reviewer tester" \
#     bash scripts/setup-team-tmux.sh
#   SESSION=myteam bash scripts/setup-team-tmux.sh
#
# See docs/TEAM-MODE.md for the full writeup.

set -euo pipefail

usage() { sed -n '2,16p' "$0" | sed 's/^# //; s/^#//'; }

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  usage
  exit 0
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AGENTS_DIR="$REPO_ROOT/agents"
TEAM_DIR="${TEAM_DIR:-$REPO_ROOT/.claude-team}"
SESSION="${SESSION:-claude-team}"
read -r -a ROLES <<< "${TEAM_ROLES:-orchestrator planner implementer reviewer}"

command -v tmux >/dev/null 2>&1 || { echo "error: tmux not found. Install tmux first." >&2; exit 1; }
command -v claude >/dev/null 2>&1 || { echo "error: claude CLI not found. See https://claude.ai/code" >&2; exit 1; }

if tmux has-session -t "$SESSION" 2>/dev/null; then
  echo "error: tmux session '$SESSION' already exists. Attach with: tmux attach -t $SESSION" >&2
  exit 1
fi

mkdir -p "$TEAM_DIR"

role_file() {
  local role="$1" f
  f="$(ls "$AGENTS_DIR"/[0-9][0-9]-"$role".md 2>/dev/null | head -1)"
  if [[ -z "$f" ]]; then
    echo "error: no agents/NN-$role.md found for role '$role'" >&2
    return 1
  fi
  printf '%s\n' "$f"
}

# Seeds $TEAM_DIR/<role>/CLAUDE.md from the matching agents/NN-<role>.md,
# stripping the YAML frontmatter so the pane sees plain role instructions.
# Every failure here is explicit — nothing is masked by a later echo.
seed_pane_dir() {
  local role="$1" src dest
  src="$(role_file "$role")" || return 1
  dest="$TEAM_DIR/$role"
  mkdir -p "$dest" || return 1
  awk 'BEGIN{n=0} /^---$/{n++; next} n>=2{print}' "$src" > "$dest/CLAUDE.md" || return 1
  printf '%s\n' "$dest"
}

# Seed every role's CLAUDE.md before touching tmux at all, so a bad role
# name in TEAM_ROLES fails fast instead of leaving a half-built session.
PANE_DIRS=()
for role in "${ROLES[@]}"; do
  dir="$(seed_pane_dir "$role")" || exit 1
  PANE_DIRS+=("$dir")
done

echo "Building team '$SESSION' — roles: ${ROLES[*]}"

# From here on we're mutating tmux state. If anything fails before the team
# is fully up, tear down only the session this run created — don't leave a
# half-built team behind. Once setup succeeds, drop the trap so a normal
# `tmux detach` (or this script exiting after attaching) leaves the team
# running, which is the whole point of Team Mode.
cleanup_on_failure() { tmux kill-session -t "$SESSION" 2>/dev/null || true; }
trap cleanup_on_failure ERR

PANE_IDS=()
PANE_IDS+=("$(tmux new-session -d -s "$SESSION" -n team -c "${PANE_DIRS[0]}" -P -F '#{pane_id}')")

for dir in "${PANE_DIRS[@]:1}"; do
  PANE_IDS+=("$(tmux split-window -t "${SESSION}:team" -c "$dir" -P -F '#{pane_id}')")
  # Re-tile after every split, not just at the end — splitting the same
  # pane repeatedly without rebalancing runs out of room by the 4th or 5th
  # role and tmux starts refusing to split further.
  tmux select-layout -t "${SESSION}:team" tiled >/dev/null
done

# Address panes by the IDs tmux actually handed back, not by the
# team.0 / team.$idx positions we assume they landed in.
for pid in "${PANE_IDS[@]}"; do
  tmux send-keys -t "$pid" "claude" C-m
done

trap - ERR

echo "Team ready → tmux attach -t $SESSION"
echo "Each pane's CLAUDE.md is seeded from agents/NN-<role>.md → $TEAM_DIR/<role>/CLAUDE.md"
echo "Enable Remote Control inside any pane to drive that role from the Claude mobile app."

if [[ -z "${TMUX:-}" ]]; then
  tmux attach -t "$SESSION"
fi
