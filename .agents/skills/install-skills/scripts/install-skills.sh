#!/usr/bin/env bash
# install-skills.sh - make this repo's skills available to every
# Claude Code and Qwen Code session on this machine (or on another one).
#
# For each skill folder (the repo's .agents/skills/<name>/, or skills/<name>/
# in an unpacked artifact) it creates:
#   ~/.claude/skills/<name>  -> skill   (Claude Code personal skills)
#   ~/.agents/skills/<name>  -> skill   (Qwen Code reads this natively; so do
#                                        other agents that use ~/.agents)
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
#   --pack FILE.tar.gz    write the skills to an archive: <name>/skills/<skill>/...
#                         plus <name>/install.sh, AGENTS.md, README.md, LICENSE,
#                         VERSION. FILE "-" writes to stdout. On the other machine:
#                           tar -xzf FILE.tar.gz && bash <name>/install.sh
#   --from FILE.tar.gz    install straight from such an archive (FILE "-" = stdin)
#   --from-dir DIR        install from an unpacked archive (what install.sh runs)
#                         Both copy the skills to $SKILLS_STORE/<name>/ (default
#                         ~/.local/share/agent-skills), replacing an older copy, and
#                         link them from there, so the download can be deleted.
#   --remote [USER@]HOST  pack, stream over ssh and install on HOST in one step
#                         (needs only bash, tar and gzip there). Set SKILLS_SSH to
#                         change the ssh command, e.g. SKILLS_SSH="ssh -p 2222".
# Override target dirs with CLAUDE_SKILLS_DIR / AGENTS_SKILLS_DIR.
set -euo pipefail

mode=link force=0 uninstall=0 dry=0 pack="" from="" from_dir="" remote=""
pass=()    # options forwarded to the installer run from an artifact
while [ $# -gt 0 ]; do
  case "$1" in
    --copy) mode=copy; pass+=(--copy) ;; --force) force=1; pass+=(--force) ;;
    --dry-run) dry=1; pass+=(--dry-run) ;; --uninstall) uninstall=1 ;;
    --pack|--from|--from-dir|--remote)
      [ $# -ge 2 ] || { echo "$1 needs an argument" >&2; exit 1; }
      case "$1" in --pack) pack=$2 ;; --from) from=$2 ;; --from-dir) from_dir=$2 ;; --remote) remote=$2 ;; esac
      shift ;;
    -h|--help) sed -n '2,35p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done
STORE=${SKILLS_STORE:-$HOME/.local/share/agent-skills}
MARK=.installed-from   # written into copied skills: the skills folder they came from

# Prints the installer inside an unpacked artifact or repo folder $1.
find_installer() {
  local r
  for r in skills .agents/skills; do
    [ -f "$1/$r/install-skills/scripts/install-skills.sh" ] && { echo "$1/$r/install-skills/scripts/install-skills.sh"; return 0; }
  done
  return 1
}

# Copies unpacked artifact folder $1 into $STORE/<name> and runs the installer there.
# $2 = "move" when $1 is a temporary unpack that may be moved instead of copied.
install_unpacked() {
  local top=${1%/} how=$2 name inst
  inst=$(find_installer "$top") || { echo "not a skills artifact: no skills/install-skills/ in $top" >&2; exit 1; }
  name=$(basename "$top")
  if [ "$uninstall" = 1 ]; then
    inst=$(find_installer "$STORE/$name") || { echo "nothing installed from $name" >&2; exit 0; }
    exec bash "$inst" --uninstall
  fi
  if [ "$dry" = 1 ]; then
    echo "would copy '$name' to $STORE/$name, then install:"
    exec bash "$inst" --dry-run ${pass[@]+"${pass[@]}"}
  fi
  if [ "$(cd "$top" && pwd -P)" != "$(cd "$STORE/$name" 2>/dev/null && pwd -P)" ]; then
    mkdir -p "$STORE"
    rm -rf "${STORE:?}/$name.new"
    if [ "$how" = move ]; then mv "$top" "$STORE/$name.new"; else cp -a "$top" "$STORE/$name.new"; fi
    rm -rf "${STORE:?}/$name"; mv "$STORE/$name.new" "$STORE/$name"
  fi
  echo "skills stored in $STORE/$name ($(cat "$STORE/$name/VERSION" 2>/dev/null || echo unknown version))"
  exec bash "$(find_installer "$STORE/$name")" ${pass[@]+"${pass[@]}"}
}

# --from / --from-dir are handled first: they must also work when this script
# is piped in (bash -s) with no repo around.
if [ -n "$from_dir" ]; then
  [ -d "$from_dir" ] || { echo "no such folder: $from_dir" >&2; exit 1; }
  install_unpacked "$(cd "$from_dir" && pwd -P)" copy
fi
if [ -n "$from" ]; then
  [ "$from" = - ] || [ -f "$from" ] || { echo "no such artifact: $from" >&2; exit 1; }
  mkdir -p "$STORE"
  tmp=$(mktemp -d "$STORE/.unpack.XXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  if [ "$from" = - ]; then tar -xzf - -C "$tmp"; else tar -xzf "$from" -C "$tmp"; fi
  set -- "$tmp"/*/
  [ $# -eq 1 ] && [ -d "$1" ] || { echo "not a skills artifact (expected one top folder)" >&2; exit 1; }
  install_unpacked "$1" move
fi

# Locate the skills folder this installer belongs to, and the repo/artifact root.
SKILL_HOME=$(cd "$(dirname "$0")/.." && pwd -P)    # this skill's own folder
if [ -f "$SKILL_HOME/$MARK" ]; then SRC_DIR=$(cat "$SKILL_HOME/$MARK")   # running from a --copy install
else SRC_DIR=$(dirname "$SKILL_HOME"); fi
[ -d "$SRC_DIR" ] || { echo "no skills found at $SRC_DIR" >&2; exit 1; }
REPO=$(dirname "$SRC_DIR")
[ "$(basename "$REPO")" = .agents ] && REPO=$(dirname "$REPO")
TARGETS=("${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}" "${AGENTS_SKILLS_DIR:-$HOME/.agents/skills}")

pack_to() {   # $1 = output file or "-"
  local name stage
  name=$(basename "$REPO"); stage=$(mktemp -d)
  mkdir -p "$stage/$name"
  cp -a "$SRC_DIR" "$stage/$name/skills"        # visible folder (no leading dot)
  find "$stage/$name" -name "$MARK" -delete
  for f in AGENTS.md README.md LICENSE; do [ -f "$REPO/$f" ] && cp -a "$REPO/$f" "$stage/$name/"; done
  { git -C "$REPO" describe --always --dirty 2>/dev/null || cat "$REPO/VERSION" 2>/dev/null || date +%Y%m%d-%H%M%S; } > "$stage/$name/VERSION"
  cat > "$stage/$name/install.sh" <<'EOF'
#!/usr/bin/env bash
# Installs the skills in ./skills/ for Claude Code (~/.claude/skills) and Qwen Code
# (~/.agents/skills). The folder is first copied to ~/.local/share/agent-skills/,
# so this download can be deleted afterwards.
# Options: --dry-run, --force, --copy, --uninstall (see skills/install-skills/SKILL.md)
here=$(cd "$(dirname "$0")" && pwd -P)
exec bash "$here/skills/install-skills/scripts/install-skills.sh" --from-dir "$here" "$@"
EOF
  chmod +x "$stage/$name/install.sh"
  if [ "$1" = - ]; then tar -czf - -C "$stage" "$name"; else tar -czf "$1" -C "$stage" "$name"; fi
  rm -rf "$stage"
}
if [ -n "$pack" ]; then
  pack_to "$pack"
  [ "$pack" = - ] || echo "wrote $pack ($(tar -tzf "$pack" | grep -c '/SKILL.md$') skills). On the other machine: tar -xzf $(basename "$pack") && bash $(basename "$REPO")/install.sh" >&2
  exit 0
fi
if [ -n "$remote" ]; then
  # Stream the artifact; the remote side unpacks it to a temp dir and runs its install.sh.
  # Forwarded options are fixed flags, so quoting is safe.
  rcmd='set -e; d=$(mktemp -d); trap "rm -rf \$d" EXIT; tar -xzf - -C "$d"; bash "$d"/*/install.sh'" ${pass[*]+${pass[*]}}"
  pack_to - | ${SKILLS_SSH:-ssh} "$remote" "$rcmd"
  exit $?
fi

run() { if [ "$dry" = 1 ]; then echo "  would: $*"; else "$@"; fi; }

# True if $1 was installed from this skills folder (symlink into it, or a copy carrying our mark).
ours() {
  local t=$1
  if [ -L "$t" ]; then
    case "$(readlink -f "$t")" in "$SRC_DIR"/*) return 0 ;; esac
    # a dead link left by an older layout of the same repo/artifact (e.g. .agents/skills/)
    if [ ! -e "$t" ]; then case "$(readlink "$t")" in "$REPO"/*) return 0 ;; esac; fi
    return 1
  fi
  [ -f "$t/$MARK" ] && [ "$(cat "$t/$MARK")" = "$SRC_DIR" ]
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
      [ "$dry" = 1 ] || echo "$SRC_DIR" > "$t/$MARK"
    fi
    echo "  $mode $name"; installed=$((installed+1))
  done
done
[ "$uninstall" = 1 ] || echo "done: $installed installed, $skipped skipped. Restart running sessions to pick up new skills."
