#!/usr/bin/env bash
# rsync-keep - rsync that can never lose a file in the destination.
#
# Install as lsyncd's rsync binary (rsync = { binary = "/usr/local/bin/rsync-keep" })
# or call it directly for a one-shot sync:  rsync-keep -a -i SRC/ DST/
#
#   * Refuses to run if given any delete option (--delete*, --del,
#     --remove-source-files, --remove-sent-files), so a wrong lsyncd setting
#     (delete = true / "startup" / "running") fails loudly instead of deleting.
#   * Every destination file that rsync overwrites or replaces (including a file
#     replaced by a directory of the same name) is moved first to
#     DST/.sync-backups/<YYYYmmdd-HHMMSS>-<pid>/ - a new folder per run, so
#     older backups are never overwritten.
#   * The backup area is excluded from syncing.
# All other arguments are passed to rsync unchanged.
set -u
for a in "$@"; do
  case "$a" in
    --del|--delete|--delete-*|--remove-source-files|--remove-sent-files)
      echo "rsync-keep: refusing '$a': this sync must never delete files" >&2
      exit 1 ;;
  esac
done
exec "${RSYNC_KEEP_RSYNC:-/usr/bin/rsync}" \
  --backup --backup-dir=".sync-backups/$(date +%Y%m%d-%H%M%S)-$$" \
  --exclude=/.sync-backups/ "$@"
