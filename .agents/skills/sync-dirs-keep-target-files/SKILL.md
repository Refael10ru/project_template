---
name: sync-dirs-keep-target-files
description: Use when a directory on Linux must be kept synced to another directory (one-way source → target, continuously or once) and files that exist only in the target must never be deleted or lost - backups, mirrors, deploy/staging folders, USB or NAS copies. Covers lsyncd and rsync setup, delete flags, file-vs-folder name clashes, edits made on the target side, and verifying nothing was lost.
---

# Sync two directories with lsyncd, never losing target files

**Tools:** lsyncd watches the source with inotify and runs rsync after every change; at startup it does a full sync. The bundled wrapper `scripts/rsync-keep.sh` (in this skill's base directory) is used as lsyncd's rsync. Together they guarantee:

- files that exist only in the target are never deleted;
- every target file that a sync overwrites or replaces is first moved to `TARGET/.sync-backups/<time>-<pid>/`, a new folder for each run;
- any delete option makes the wrapper exit with an error instead of syncing.

Why the wrapper is needed, all reproduced on Linux:

| Problem | Without the wrapper |
|---|---|
| lsyncd's default `delete = true` (and `"startup"`, `"running"`) | Runs rsync with `--delete`; target-only files are removed |
| Source has a directory `x`, target has a file `x` | rsync removes the target file even **without** `--delete`, and the dry run does not show it |
| Someone edited a file on the target, then the source changed | The edit is overwritten |
| lsyncd with a fixed `--backup-dir` | Each later backup of a path overwrites the previous one |

## Setup

1. Install the tools: `apt install lsyncd rsync` on Debian/Ubuntu, or `dnf install epel-release && dnf install lsyncd rsync` on Fedora/RHEL.
2. Install the wrapper: `install -m 755 <skill-dir>/scripts/rsync-keep.sh /usr/local/bin/rsync-keep`
3. Preview what the first sync will copy (changes nothing). The trailing slash on SRC is required: `SRC/` means "the contents of SRC".
   ```bash
   rsync-keep -a -n -i /srv/photos/ /mnt/backup/photos/
   ```
   A line starting `>f` is a file that will be copied. The preview does **not** show target files that will be moved to `.sync-backups/`. In particular, `cd+++ x/` can mean a target *file* `x` is about to be replaced by a directory. Check those paths in the target.
4. Record the target's current files, before any sync, so you can prove later that nothing was lost. Use one list per sync pair:
   ```bash
   (cd /mnt/backup/photos && find . -path ./.sync-backups -prune -o -type f -printf '%P\n' | sort) > /var/tmp/photos-before.txt
   ```
5. Write the config. Find the path the service reads with `systemctl cat lsyncd`: it is `/etc/lsyncd/lsyncd.conf.lua` on Debian/Ubuntu and `/etc/lsyncd.conf` on Fedora/RHEL.
   - On Debian the service **exits silently when that file is missing**.
   - Create the log folder first: `mkdir -p /var/log/lsyncd`.
   ```lua
   settings {
     logfile    = "/var/log/lsyncd/lsyncd.log",
     statusFile = "/var/log/lsyncd/lsyncd.status",
   }
   sync {
     default.rsync,
     source  = "/srv/photos/",
     target  = "/mnt/backup/photos/",
     delete  = false,                                  -- REQUIRED; the default (true) deletes
     delay   = 5,                                      -- seconds to collect events per batch
     exclude = { "/.sync-backups/" },
     rsync   = { binary = "/usr/local/bin/rsync-keep", archive = true },
   }
   -- one sync { } block per source/target pair
   ```
   Add `update = true` inside `rsync = { }` only if target-side edits should win over later source changes. Those files then stay different from the source.
6. Test in the foreground: `lsyncd -nodaemon <config>`. Wait for `Startup of <src> -> <dst> finished.`, then press Ctrl-C.
   - `Error: Failure on startup` means rsync or the wrapper failed. A delete setting in the config produces this.
7. Run it as a service: `systemctl enable --now lsyncd`. Check it with `systemctl status lsyncd` and `tail /var/log/lsyncd/lsyncd.log`. Without systemd, run `lsyncd <config>`: it daemonizes unless `-nodaemon` is given. To stop it, send `kill -TERM <pid>`; it logs `TERM signal, fading` and exits a few seconds later, after the running rsync finishes.
8. For large trees, check `sysctl fs.inotify.max_user_watches`. You need at least one watch per directory. To raise it:
   ```bash
   echo fs.inotify.max_user_watches=524288 > /etc/sysctl.d/90-lsyncd.conf && sysctl --system
   ```

**One-off sync, without the service:** `rsync-keep -a -i -c SRC/ DST/`. `-c` compares contents, which catches source edits that kept the same size and timestamp; rsync's default quick check skips those. Exit 0 means OK, 24 means source files vanished during the copy (harmless), 23 means a partial transfer. A partial transfer usually means the source has a file `x` where the target has a non-empty directory `x`: rename it by hand.

## Never use

| Instead of | Because |
|---|---|
| `rsync --delete*`, `--remove-source-files` | Deletes files in the target (or the source) |
| lsyncd `delete = true` / `"startup"` / `"running"`, or no `delete` line | Runs rsync with `--delete` |
| `rclone sync`, `rclone bisync` | Deletes target-only files (`rclone copy` does not) |
| `while inotifywait …; do rsync …; done` | Changes made while rsync runs fire no event and are missed. lsyncd keeps watching during a sync |

## Verify

- **Target is complete:** `rsync -a -n -i -c --exclude=/.sync-backups/ SRC/ DST/` prints nothing, apart from files kept on purpose by `update = true` and paths where the source has a file but the target has a non-empty directory (rsync exit 23; rename by hand).
- **Nothing in the target was lost:** every file in the list from step 4 must still be a file in DST or in a backup folder. This prints nothing when all is well:
  ```bash
  DST=/mnt/backup/photos
  while IFS= read -r f; do [ -f "$DST/$f" ] || ls "$DST"/.sync-backups/*/"$f" >/dev/null 2>&1 || echo "LOST: $f"; done < /var/tmp/photos-before.txt
  ```
  Checking only that each path still exists is not enough, because a file replaced by a directory keeps its path.

## Tell the user

- The first sync makes the target match the source. Target files that differ, including target-side edits and files where the source has a directory, are moved into `.sync-backups/<run>/`, not left in place. With `update = true`, newer target files stay in place instead.
- Files deleted or renamed in the source stay in the target under their old names, so the target only grows.
  - To list candidates for cleanup without changing anything: `rsync -a -n -i --delete --exclude=/.sync-backups/ SRC/ DST/ | grep '^\*deleting'`
  - That list also contains the genuine target-only files, so the user deletes what they choose by hand.
- `.sync-backups/` grows with every overwrite and is never pruned automatically. Any pruning is the user's decision, because backups can hold the only copy of a target-side edit.
