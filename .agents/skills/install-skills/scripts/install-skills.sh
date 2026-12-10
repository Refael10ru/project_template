#!/usr/bin/env bash
# install-skills.sh - make this repo's skills available to every local
# Claude Code and Qwen Code session on this machine.
#
# For each .agents/skills/<name>/ in the repo it creates:
#   ~/.claude/skills/<name>  -> repo skill   (Claude Code personal skills)
#   ~/.agents/skills/<name>  -> repo skill   (Qwen Code reads this natively; so do
#                                             other agents that use ~/.agents)
# Symlinks mean a `git pull` in the repo updates every session. Use --copy if the
# repo checkout won't stay on the machine; then re-run after pulling.
#
# Usage: bash .agents/skills/install-skills/scripts/install-skills.sh [OPTIONS]
#   --copy       copy folders instead of symlinking
#   --force      replace an existing skill of the same name that this repo did not
#                install (the old one is moved to <dir>-replaced/<name>-<time>, outside
#                the skills folder so it is not loaded as a duplicate)
#   --uninstall  remove only the skills this script installed from this repo
#   --dry-run    print what would happen
#
# Artifact (installing on another machine):
#   --pack FILE.tar.gz    write this repo's skills (plus this installer) to a
#                         self-contained archive; FILE "-" writes to stdout
#   --from FILE.tar.gz    install from such an archive: it is unpacked to
#                         $SKILLS_STORE/<name>/ (default ~/.local/share/agent-skills),
#                         replacing any older unpack, and installed from there.
#                         FILE "-" reads stdin. Combine with --copy/--force/--dry-run.
#   --remote [USER@]HOST  pack, stream over ssh and run --from on HOST in one step
#                         (needs only bash, tar and gzip there). Set SKILLS_SSH to
#                         change the ssh command, e.g. SKILLS_SSH="ssh -p 2222".
# Override target dirs with CLAUDE_SKILLS_DIR / AGENTS_SKILLS_DIR.
set -euo pipefail

mode=link force=0 uninstall=0 dry=0 pack="" from="" remote=""
pass=()    # options forwarded to the installer run from an artifact
while [ $# -gt 0 ]; do
  case "$1" in
    --copy) mode=copy; pass+=(--copy) ;; --force) force=1; pass+=(--force) ;;
    --dry-run) dry=1; pass+=(--dry-run) ;; --uninstall) uninstall=1 ;;
    --pack|--from|--remote)
      [ $# -ge 2 ] || { echo "$1 needs an argument" >&2; exit 1; }
      case "$1" in --pack) pack=$2 ;; --from) from=$2 ;; --remote) remote=$2 ;; esac; shift ;;
    -h|--help) sed -n '2,34p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done
INSTALLER_REL=.agents/skills/install-skills/scripts/install-skills.sh
STORE=${SKILLS_STORE:-$HOME/.local/share/agent-skills}

# --from: unpack an artifact into the store, then hand over to the installer inside it.
# Handled first: it must also work when this script is piped in (bash -s) with no repo around.
if [ -n "$from" ]; then
  [ "$uninstall" = 0 ] || { echo "--uninstall cannot be combined with --from" >&2; exit 1; }
  [ "$from" = - ] || [ -f "$from" ] || { echo "no such artifact: $from" >&2; exit 1; }
  mkdir -p "$STORE"
  tmp=$(mktemp -d "$STORE/.unpack.XXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  if [ "$from" = - ]; then tar -xzf - -C "$tmp"; else tar -xzf "$from" -C "$tmp"; fi
  set -- "$tmp"/*/
  [ $# -eq 1 ] && [ -f "$1$INSTALLER_REL" ] || { echo "not a skills artifact (expected one top folder containing $INSTALLER_REL)" >&2; exit 1; }
  name=$(basename "$1")
  if [ "$dry" = 1 ]; then
    echo "would unpack '$name' to $STORE/$name, then install:"
    bash "$1$INSTALLER_REL" --dry-run ${pass[@]+"${pass[@]}"}; exit $?
  fi
  rm -rf "${STORE:?}/$name"; mv "$1" "$STORE/$name"
  echo "unpacked $name to $STORE/$name ($(cat "$STORE/$name/VERSION" 2>/dev/null || echo unknown version))"
  bash "$STORE/$name/$INSTALLER_REL" ${pass[@]+"${pass[@]}"}; exit $?
fi

SKILL_HOME=$(cd "$(dirname "$0")/.." && pwd -P)    # this skill's own folder
MARK=.installed-from   # written into copied skills so they can be recognised later
if [ -f "$SKILL_HOME/$MARK" ]; then REPO=$(cat "$SKILL_HOME/$MARK")   # running from a --copy install
else REPO=$(cd "$SKILL_HOME/../../.." && pwd -P); fi
SRC_DIR="$REPO/.agents/skills"
[ -d "$SRC_DIR" ] || { echo "no skills found at $SRC_DIR" >&2; exit 1; }
TARGETS=("${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}" "${AGENTS_SKILLS_DIR:-$HOME/.agents/skills}")

# --pack: <name>/{.agents/skills, AGENTS.md, README.md, LICENSE, VERSION} as a .tar.gz.
pack_to() {   # $1 = output file or "-"
  local name stage
  name=$(basename "$REPO"); stage=$(mktemp -d)
  mkdir -p "$stage/$name/.agents"
  cp -a "$SRC_DIR" "$stage/$name/.agents/skills"
  find "$stage/$name" -name "$MARK" -delete
  for f in AGENTS.md README.md LICENSE; do [ -f "$REPO/$f" ] && cp -a "$REPO/$f" "$stage/$name/"; done
  { git -C "$REPO" describe --always --dirty 2>/dev/null || cat "$REPO/VERSION" 2>/dev/null || date +%Y%m%d-%H%M%S; } > "$stage/$name/VERSION"
  if [ "$1" = - ]; then tar -czf - -C "$stage" "$name"; else tar -czf "$1" -C "$stage" "$name"; fi
  rm -rf "$stage"
}
if [ -n "$pack" ]; then
  pack_to "$pack"
  [ "$pack" = - ] || echo "wrote $pack ($(tar -tzf "$pack" | grep -c '/SKILL.md$') skills). On the other machine: bash <(tar -xzOf $(basename "$pack") $(basename "$REPO")/$INSTALLER_REL) --from $(basename "$pack")" >&2
  exit 0
fi
if [ -n "$remote" ]; then
  # Stream the artifact; the remote side saves it, extracts this installer from it
  # and runs --from on it. Forwarded options are fixed flags, so quoting is safe.
  rcmd='set -e; a=$(mktemp); trap "rm -f \$a" EXIT; cat > "$a"; tar -xzOf "$a" "'"$(basename "$REPO")/$INSTALLER_REL"'" | bash -s -- --from "$a"'" ${pass[*]+${pass[*]}}"
  pack_to - | ${SKILLS_SSH:-ssh} "$remote" "$rcmd"
  exit $?
fi

run() { if [ "$dry" = 1 ]; then echo "  would: $*"; else "$@"; fi; }

# True if $1 was installed from this repo (symlink into it, or a copy carrying our mark).
ours() {
  local t=$1
  if [ -L "$t" ]; then
    case "$(readlink -f "$t")" in "$SRC_DIR"/*) return 0 ;; esac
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
      run cp -a "$skill" "$t"
      [ "$dry" = 1 ] || echo "$REPO" > "$t/$MARK"
    fi
    echo "  $mode $name"; installed=$((installed+1))
  done
done
[ "$uninstall" = 1 ] || echo "done: $installed installed, $skipped skipped. Restart running sessions to pick up new skills."
