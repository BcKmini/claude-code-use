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
  [[ -n "$f" ]] || { echo "error: no agents/NN-$role.md found for role '$role'" >&2; exit 1; }
  echo "$f"
}

# Seeds $TEAM_DIR/<role>/CLAUDE.md from the matching agents/NN-<role>.md,
# stripping the YAML frontmatter so the pane sees plain role instructions.
seed_pane_dir() {
  local role="$1" src dest
  src="$(role_file "$role")"
  dest="$TEAM_DIR/$role"
  mkdir -p "$dest"
  awk 'BEGIN{n=0} /^---$/{n++; next} n>=2{print}' "$src" > "$dest/CLAUDE.md"
  echo "$dest"
}

echo "Building team '$SESSION' — roles: ${ROLES[*]}"

first_dir="$(seed_pane_dir "${ROLES[0]}")"
tmux new-session -d -s "$SESSION" -n team -c "$first_dir"
tmux send-keys -t "${SESSION}:team.0" "claude" C-m

idx=0
for role in "${ROLES[@]:1}"; do
  idx=$((idx + 1))
  dir="$(seed_pane_dir "$role")"
  tmux split-window -t "${SESSION}:team" -c "$dir"
  tmux send-keys -t "${SESSION}:team.${idx}" "claude" C-m
done

tmux select-layout -t "${SESSION}:team" tiled >/dev/null

echo "Team ready → tmux attach -t $SESSION"
echo "Each pane's CLAUDE.md is seeded from agents/NN-<role>.md → $TEAM_DIR/<role>/CLAUDE.md"
echo "Enable Remote Control inside any pane to drive that role from the Claude mobile app."

if [[ -z "${TMUX:-}" ]]; then
  tmux attach -t "$SESSION"
fi
