#!/usr/bin/env bash
# install-skills.sh - make this repo's skills available to every local
# Claude Code and Qwen Code session on this machine.
#
# For each .agents/skills/<name>/ in the repo it creates:
#   ~/.claude/skills/<name>  -> repo skill   (Claude Code personal skills)
#   ~/.agents/skills/<name>  -> repo skill   (Qwen Code reads this natively; so do
#                                             other agents that use ~/.agents)
# Symlinks mean a `git pull` in the repo updates every session. Use --copy where
# symlinks are unavailable (e.g. Windows Git Bash without Developer Mode); then
# re-run after pulling.
#
# Usage: bash .agents/skills/install-skills/scripts/install-skills.sh [--copy] [--force] [--uninstall] [--dry-run]
#   --copy       copy folders instead of symlinking
#   --force      replace an existing skill of the same name that this repo did not
#                install (the old one is moved to <dir>-replaced/<name>-<time>, outside
#                the skills folder so it is not loaded as a duplicate)
#   --uninstall  remove only the skills this script installed from this repo
#   --dry-run    print what would happen
# Override target dirs with CLAUDE_SKILLS_DIR / AGENTS_SKILLS_DIR.
set -euo pipefail

mode=link force=0 uninstall=0 dry=0
for a in "$@"; do
  case "$a" in
    --copy) mode=copy ;; --force) force=1 ;; --uninstall) uninstall=1 ;; --dry-run) dry=1 ;;
    -h|--help) sed -n '2,21p' "$0"; exit 0 ;;
    *) echo "unknown option: $a" >&2; exit 1 ;;
  esac
done

SKILL_HOME=$(cd "$(dirname "$0")/.." && pwd -P)    # this skill's own folder
MARK=.installed-from   # written into copied skills so they can be recognised later
if [ -f "$SKILL_HOME/$MARK" ]; then REPO=$(cat "$SKILL_HOME/$MARK")   # running from a --copy install
else REPO=$(cd "$SKILL_HOME/../../.." && pwd -P); fi
SRC_DIR="$REPO/.agents/skills"
[ -d "$SRC_DIR" ] || { echo "no skills found at $SRC_DIR" >&2; exit 1; }
TARGETS=("${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}" "${AGENTS_SKILLS_DIR:-$HOME/.agents/skills}")

run() { if [ "$dry" = 1 ]; then echo "  would: $*"; else "$@"; fi; }

# True if $1 was installed from this repo (symlink into it, or a copy carrying our mark).
ours() {
  local t=$1
  if [ -L "$t" ]; then
    case "$(readlink "$t")" in "$SRC_DIR"/*) return 0 ;; esac
    return 1
  fi
  [ -f "$t/$MARK" ] && [ "$(cat "$t/$MARK")" = "$REPO" ]
}

installed=0 skipped=0
for dir in "${TARGETS[@]}"; do
  echo "$dir"
  run mkdir -p "$dir"
  for skill in "$SRC_DIR"/*/; do
    skill=${skill%/}; name=$(basename "$skill")
    [ -f "$skill/SKILL.md" ] || continue
    t="$dir/$name"

    if [ "$uninstall" = 1 ]; then
      if ours "$t"; then run rm -rf "$t"; echo "  removed $name"; fi
      continue
    fi

    if [ -e "$t" ] || [ -L "$t" ]; then
      if ours "$t"; then
        run rm -rf "$t"                         # refresh our own install
      elif [ "$force" = 1 ]; then
        bk="$dir-replaced/$name-$(date +%Y%m%d-%H%M%S)"
        run mkdir -p "$dir-replaced"; run mv "$t" "$bk"; echo "  moved existing $name to $bk"
      else
        echo "  SKIP $name: $t exists and was not installed from this repo (use --force)"
        skipped=$((skipped+1)); continue
      fi
    fi

    if [ "$mode" = link ]; then
      run ln -s "$skill" "$t"
    else
      run cp -R "$skill" "$t"
      [ "$dry" = 1 ] || echo "$REPO" > "$t/$MARK"
    fi
    echo "  $mode $name"; installed=$((installed+1))
  done
done
[ "$uninstall" = 1 ] || echo "done: $installed installed, $skipped skipped. Restart running sessions to pick up new skills."
