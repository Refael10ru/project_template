#!/usr/bin/env bash
# safe-sync.sh - one-way sync SRC -> DST that never loses a file already in DST.
#
#   * Files that exist only in DST are never touched (rsync without any --delete*).
#   * Any DST file that rsync overwrites or replaces (incl. a file replaced by a
#     directory of the same name) is first moved to DST/.sync-backups/<timestamp>/.
#   * After every run it proves that each file that was in DST before the run is
#     still in DST or in that run's backup dir; otherwise it exits 3.
#
# Usage: bash safe-sync.sh [options] SRC DST
#   -n, --dry-run        show what would change, change nothing
#   -u, --keep-newer     never overwrite a DST file whose mtime is newer than SRC's
#   -c, --checksum       compare content, not size+mtime (slower; catches same-size,
#                        same-mtime edits that the default quick check misses)
#       --fat            target is FAT/exFAT/SMB without unix perms: use -rt and a
#                        2s mtime window instead of -a
#   -x, --exclude PAT    rsync exclude pattern (repeatable)
#
# One-shot only. For continuous sync use a tool with a built-in watch loop
# (lsyncd, robocopy /MON, unison -repeat) - see SKILL.md.
#
# Exit codes: 0 ok | 1 usage/env error | 2 rsync failed | 3 a DST file went missing
#             | 4 partial transfer (rsync 23) - DST is safe but not complete
set -uo pipefail

BACKUP_NAME=.sync-backups
dry=0 keep_newer=0 checksum=0 fat=0
excludes=()

die() { echo "safe-sync: $*" >&2; exit 1; }
log() { echo "safe-sync: $*" >&2; }

while [ $# -gt 0 ]; do
  case "$1" in
    -n|--dry-run) dry=1 ;;
    -u|--keep-newer) keep_newer=1 ;;
    -c|--checksum) checksum=1 ;;
    --fat) fat=1 ;;
    -x|--exclude) [ $# -ge 2 ] || die "--exclude needs a pattern"; excludes+=("--exclude=$2"); shift ;;
    -h|--help) sed -n '2,23p' "$0"; exit 0 ;;
    --) shift; break ;;
    -*) die "unknown option: $1" ;;
    *) break ;;
  esac
  shift
done
[ $# -eq 2 ] || die "usage: safe-sync.sh [options] SRC DST   (see --help)"
command -v rsync >/dev/null || die "rsync not found (Debian/Ubuntu: apt install rsync; macOS: brew install rsync)"
# macOS ships openrsync or rsync 2.6.9; this script is tested with rsync 3.x only.
rsync_ver=$(rsync --version 2>&1); rsync_ver=${rsync_ver%%$'\n'*}   # first line, no pipe (pipefail-safe)
[[ $rsync_ver =~ rsync\ +version\ +v?[3-9] ]] \
  || die "need rsync 3.x, found: $rsync_ver (macOS: brew install rsync, then put Homebrew's bin first in PATH)"

[ -d "$1" ] || die "source is not a directory: $1"
mkdir -p "$2" || die "cannot create target: $2"
SRC=$(cd "$1" && pwd -P) DST=$(cd "$2" && pwd -P)
case "$DST/" in "$SRC/"*) die "target is the source or inside it: $DST" ;; esac
case "$SRC/" in "$DST/"*) die "source is inside the target: $SRC" ;; esac

# Lists every regular file and symlink under DST (relative, NUL-separated),
# excluding the backup area. Works with GNU and BSD/macOS find.
list_dst_files() {
  (cd "$DST" && find . -path "./$BACKUP_NAME" -prune -o \( -type f -o -type l \) -print0)
}

# Warns about name clashes where SRC and DST disagree on file vs directory.
# rsync's dry-run itemize output does not show these, so check them explicitly.
report_type_clashes() {
  local p n=0
  while IFS= read -r -d '' p; do
    if [ -e "$DST/$p" ] && [ ! -d "$DST/$p" ]; then
      log "CLASH: '$p' is a directory in source but a file in target -> target file will be moved to $BACKUP_NAME/"
      n=$((n+1))
    fi
  done < <(cd "$SRC" && find . -mindepth 1 -type d -print0)
  while IFS= read -r -d '' p; do
    # (an EMPTY target directory is simply replaced by the file - nothing lost)
    if [ -d "$DST/$p" ] && [ ! -L "$DST/$p" ] && [ -n "$(ls -A "$DST/$p")" ]; then
      log "CLASH: '$p' is a file in source but a non-empty directory in target -> rsync will skip it (exit 23); resolve by hand"
      n=$((n+1))
    fi
  done < <(cd "$SRC" && find . \( -type f -o -type l \) -print0)
  return 0
}

build_rsync_args() {   # $1 = backup subdir (relative to DST)
  if [ "$fat" = 1 ]; then args=(-rt --modify-window=2); else args=(-a); fi
  args+=(-i --exclude="/$BACKUP_NAME/" --backup --backup-dir="$BACKUP_NAME/$1")
  [ "$keep_newer" = 1 ] && args+=(-u)
  [ "$checksum" = 1 ] && args+=(-c)
  [ ${#excludes[@]} -gt 0 ] && args+=("${excludes[@]}")
  return 0
}

sync_once() {
  local ts rc before missing=0 p
  ts=$(date +%Y%m%d-%H%M%S)-$$   # PID keeps same-second runs apart
  build_rsync_args "$ts"
  report_type_clashes

  if [ "$dry" = 1 ]; then
    log "DRY RUN: rsync ${args[*]} -n $SRC/ $DST/"
    rsync "${args[@]}" -n "$SRC/" "$DST/"; rc=$?
    [ $rc -eq 0 ] || [ $rc -eq 23 ] || [ $rc -eq 24 ] || { log "rsync dry run failed (exit $rc)"; return 2; }
    log "dry run done; lines starting '>f' are files that would be copied (target copies go to $BACKUP_NAME/)"
    [ $rc -eq 23 ] && { log "the real run would be PARTIAL (exit 4): fix the errors above first"; return 4; }
    return 0
  fi

  before=$(mktemp) || return 1
  list_dst_files > "$before"

  rsync "${args[@]}" "$SRC/" "$DST/"; rc=$?

  # Prove nothing in DST was lost: every pre-existing file is still there
  # (as a file/symlink) or was saved in this run's backup dir.
  while IFS= read -r -d '' p; do
    if [ ! -f "$DST/$p" ] && [ ! -L "$DST/$p" ] \
       && [ ! -e "$DST/$BACKUP_NAME/$ts/$p" ] && [ ! -L "$DST/$BACKUP_NAME/$ts/$p" ]; then
      log "LOST: $p"; missing=$((missing+1))
    fi
  done < "$before"
  rm -f "$before"
  rmdir "$DST/$BACKUP_NAME/$ts" "$DST/$BACKUP_NAME" 2>/dev/null   # drop if empty
  [ -d "$DST/$BACKUP_NAME/$ts" ] && log "replaced target files saved in $DST/$BACKUP_NAME/$ts"

  [ $missing -eq 0 ] || { log "ERROR: $missing target file(s) missing after sync"; return 3; }
  case $rc in
    0) log "ok" ;;
    24) log "ok (some source files vanished while copying; they will be picked up next run)" ;;
    23) log "PARTIAL: some files were not transferred (see errors above); target files are intact"; return 4 ;;
    *) log "rsync failed with exit $rc; target files are intact"; return 2 ;;
  esac
  return 0
}

sync_once
exit $?
