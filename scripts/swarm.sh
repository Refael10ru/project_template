#!/usr/bin/env bash
# Start, inspect, or tear down a Claude Code swarm inside herdr.
#
#   ./scripts/swarm.sh up       create a worktree + herdr pane + Claude agent per worker,
#                               then turn the current pane into the coordinator
#   ./scripts/swarm.sh status   show herdr agents and git worktrees
#   ./scripts/swarm.sh down     stop the workers and remove their worktrees
#                               (branches swarm/* are kept; add --purge to delete them)
#
# Workers are "name:role" pairs; role must match a file in .claude/agents/<role>.md.
# Override with:  SWARM_WORKERS="api:implementer ui:implementer reviewer:reviewer" ./scripts/swarm.sh up
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

WORKERS="${SWARM_WORKERS:-impl-1:implementer impl-2:implementer reviewer:reviewer tester:tester}"
BASE="${SWARM_BASE:-$(git rev-parse --abbrev-ref HEAD)}"
WT_DIR="$ROOT/.worktrees"
TIMEOUT_MS="${SWARM_START_TIMEOUT_MS:-120000}"
# This template is meant for disposable sandboxes where nobody is around to click "approve",
# so every agent runs with permission checks bypassed. Set SWARM_PERMISSION_MODE=acceptEdits
# (or default) to get prompts back on a machine you care about.
PERMISSION_MODE="${SWARM_PERMISSION_MODE:-bypassPermissions}"
CLAUDE_ARGS=(--permission-mode "$PERMISSION_MODE")
# Claude Code refuses bypass mode as root unless it is told it's inside a sandbox.
[[ $EUID -eq 0 && "$PERMISSION_MODE" == bypassPermissions ]] && export IS_SANDBOX=1

die() { echo "swarm: $*" >&2; exit 1; }

require_herdr_pane() {
  command -v herdr >/dev/null || die "herdr not installed; run ./scripts/setup.sh"
  # herdr's CLI talks to the server that owns the current pane.
  [[ "${HERDR_ENV:-}" == "1" ]] || die "run this from inside a herdr pane (start 'herdr' first)"
}

# Pull a pane id out of herdr's JSON output without depending on its exact shape.
pane_id_from_json() {
  jq -r 'first(.. | objects | (.pane_id // .id // empty)) // empty'
}

cmd_up() {
  require_herdr_pane
  [[ "$PERMISSION_MODE" == bypassPermissions ]] &&
    echo "swarm: agents run with --permission-mode bypassPermissions (sandbox only!)" >&2
  mkdir -p "$WT_DIR"
  local direction=right
  for spec in $WORKERS; do
    local name="${spec%%:*}" role="${spec##*:}"
    [[ -f ".claude/agents/$role.md" ]] || die "unknown role '$role' (no .claude/agents/$role.md)"

    if herdr agent get "$name" >/dev/null 2>&1; then
      echo "• $name already running, skipping"; continue
    fi

    local wt="$WT_DIR/$name"
    if [[ ! -d "$wt" ]]; then
      if git show-ref --verify --quiet "refs/heads/swarm/$name"; then
        git worktree add -q "$wt" "swarm/$name"
      else
        git worktree add -q -b "swarm/$name" "$wt" "$BASE"
      fi
    fi

    local pane
    pane="$(herdr pane split --current --direction "$direction" --cwd "$wt" --no-focus | pane_id_from_json)"
    [[ -n "$pane" ]] || die "could not read pane id from 'herdr pane split' output"
    direction=$([[ $direction == right ]] && echo down || echo right)

    # Each worker is an interactive Claude Code session running as its role's subagent.
    herdr agent start "$name" --kind claude --pane "$pane" -- --agent "$role" "${CLAUDE_ARGS[@]}"
    herdr agent wait "$name" --until idle --timeout "$TIMEOUT_MS" >/dev/null || true
    herdr agent prompt "$name" "Your swarm name is '$name' and your role is '$role' (.claude/agents/$role.md). \
Your worktree is $wt on branch swarm/$name; base branch is $BASE. Reply 'ready' and wait for tasks from the coordinator."
    echo "• $name ($role) → pane $pane, worktree ${wt#$ROOT/}"
  done

  echo
  echo "Workers up. Starting the coordinator in this pane…"
  exec claude --agent coordinator "${CLAUDE_ARGS[@]}"
}

cmd_status() {
  require_herdr_pane
  herdr agent list
  echo
  git worktree list
}

cmd_down() {
  require_herdr_pane
  local purge="${1:-}"
  for spec in $WORKERS; do
    local name="${spec%%:*}"
    if herdr agent get "$name" >/dev/null 2>&1; then
      herdr agent send-keys "$name" ctrl+c || true
      herdr agent send-keys "$name" ctrl+c || true
    fi
    if [[ -d "$WT_DIR/$name" ]]; then
      git worktree remove --force "$WT_DIR/$name"
      echo "• removed worktree $name"
    fi
    if [[ "$purge" == "--purge" ]] && git show-ref --verify --quiet "refs/heads/swarm/$name"; then
      git branch -D "swarm/$name"
    fi
  done
  git worktree prune
  echo "Close the now-empty worker panes in herdr when you're done."
}

case "${1:-}" in
  up)     cmd_up ;;
  status) cmd_status ;;
  down)   shift; cmd_down "${1:-}" ;;
  *)      sed -n '2,13p' "$0"; exit 1 ;;
esac
