---
name: sync-dirs-keep-target-files
description: Use when keeping one directory synced to another (one-way source → target, once or continuously) where files that exist only in the target must never be deleted or lost - backups, mirrors, deploy/staging folders, USB/NAS/cloud copies. Covers rsync, lsyncd, rclone, robocopy and unison flags that delete, file-vs-folder name clashes, edits on the target side, and verifying nothing was lost.
---

# Sync two directories without losing target files

## Core rule

A one-way sync that keeps target-only files is an **additive copy**: never pass a delete flag, and **back up every target file the copy replaces**. "No `--delete`" alone is not enough. rsync still destroys target data in two cases that were reproduced while writing this skill:

| Case | What rsync does without `--delete` | Protection |
|---|---|---|
| Target has a **file** `x`, source has a **directory** `x` | Silently removes the target file to make the directory | `--backup --backup-dir=…` keeps it (`-u` and `--ignore-existing` do not) |
| Target file edited, same path changed in source | Overwrites the target edit | `--backup` keeps it; `-u` skips files newer in target |
| Source edit with **same size and same mtime second** as target | **Skips it** (quick check), sync silently incomplete | `-c` (checksum) |
| Target has a **non-empty directory** `x`, source has a **file** `x` | Error, exit **23**, file not copied (an *empty* directory is just replaced) | Resolve by hand; never "fix" with `--delete` |

rsync's dry run (`-n -i`) does **not** show the file→directory replacement. The bundled script checks for it explicitly.

## One-shot sync (Linux, macOS, WSL)

Use the bundled script `scripts/safe-sync.sh`, located in this skill's base directory. Always run it through `bash`:

```bash
bash <skill-dir>/scripts/safe-sync.sh -n SRC DST     # 1. preview, changes nothing
bash <skill-dir>/scripts/safe-sync.sh -c SRC DST     # 2. sync
```

It runs `rsync -a -i --backup --backup-dir=.sync-backups/<timestamp>-<pid>` with no delete flags. It reports name clashes first. Afterwards it proves that every file that was in DST before the run is still in DST or in that run's backup folder.

| Option | Use when |
|---|---|
| `-n` | Always, first |
| `-c` | Edits may keep the same size and mtime (generated files, fast scripted writes, restored archives) |
| `-u` | Target-side edits must stay in place, even if the source changed later (see below) |
| `--fat` | Target is FAT/exFAT/SMB without unix permissions. Uses `-rt --modify-window=2`; symlinks are skipped with a "skipping non-regular file" note |
| `-x PAT` | Exclude a pattern (repeatable) |

The script's exit codes and what to do about each:

| Code | Meaning | Next step |
|---|---|---|
| 0 | OK | Nothing |
| 1 | Bad arguments, missing or old rsync (needs 3.x; macOS ships openrsync or 2.6.9, so `brew install rsync`), or SRC/DST overlap | Read the message |
| 4 | Partial (rsync 23). A dry run returns 4 when the real run would be partial | Read the errors (usually a file-vs-directory clash) and fix by hand |
| 3 | A target file went missing | Stop and investigate |
| 2 | rsync failed | Read the rsync error |

**Default vs `-u`:** By default the source wins, and the target's previous version is saved in the backup folder. Nothing is lost, and the target matches the source. With `-u`, a newer target file is left in place, so the source change never arrives. The run still exits 0, and the completeness check below lists those files. Use `-u` only if the user says target edits should win.

Replaced target files are saved in `DST/.sync-backups/<run>/`. The script never prunes them; tell the user they exist.

If the script can't be used, run the same rsync command by hand. A **trailing slash on SRC is required**: `SRC/` copies the contents of SRC, while `SRC` creates `DST/SRC/`.

```bash
rsync -a -i -c --backup --backup-dir=.sync-backups/$(date +%Y%m%d-%H%M%S) --exclude=/.sync-backups/ SRC/ DST/
```

`--backup-dir` is relative to DST. rsync exit 24 (source files vanished during the copy) is harmless. Exit 23 means a partial transfer.

## Continuous sync: use a tool with a built-in watch loop

Don't hand-write `while inotifywait …; do rsync …; done`. Changes made while rsync is running fire no new event and are **missed** (reproduced). Use a tool whose watch loop is built in:

**Linux: lsyncd** (inotify + rsync). Tested: target-only files kept, deletes and renames in the source are not propagated, a clashing target file is backed up, and changes made during a sync are still picked up. `delete = false` is **mandatory**, because lsyncd's default (`true`) runs rsync with `--delete`. `"startup"` and `"running"` also delete.

Install it with `apt install lsyncd` (Debian/Ubuntu) or `dnf install lsyncd` (Fedora/RHEL, from EPEL). The config path depends on the distro: `/etc/lsyncd/lsyncd.conf.lua` on Debian/Ubuntu, `/etc/lsyncd.conf` on RHEL; check the unit with `systemctl cat lsyncd`. Create the log folder with `mkdir -p /var/log/lsyncd`, try the config in the foreground with `lsyncd -nodaemon <conf>`, then start it with `systemctl enable --now lsyncd`.

```lua
settings { logfile = "/var/log/lsyncd/lsyncd.log", statusFile = "/var/log/lsyncd/lsyncd.status" }
sync {
  default.rsync,
  source = "/srv/photos/",
  target = "/mnt/backup/photos/",
  delete = false,                       -- REQUIRED
  delay  = 5,                           -- seconds to batch events
  exclude = { ".sync-backups" },
  rsync = { archive = true,
            _extra = { "--backup", "--backup-dir=.sync-backups/lsyncd", "--exclude=/.sync-backups/" } },
}
```

The lsyncd backup folder name is fixed for the daemon's lifetime, so a second replacement of the same path overwrites the first backup. If people edit files on the target, add `"--update"` to `_extra`. Then target edits are never overwritten, and the backup only catches file-vs-folder clashes. Large trees may need a higher `fs.inotify.max_user_watches`.

**Windows: robocopy** (from Microsoft's documentation, not run here). Leave out `/MIR` and `/PURGE`, which are the flags that delete "extra" destination files.

```bat
robocopy "C:\Work" "D:\Mirror\Work" /E /XO /COPY:DAT /DCOPY:T /R:2 /W:5 /L
```

- Remove `/L` (list only) after checking the output. `/XO` skips files that are older in the source, so a newer target edit survives.
- For the built-in loop, add `/MOT:1`, which re-checks every minute and copies if anything changed. `/MON:n` re-runs only after **more than** n changes, so on its own it can sit on a single change. With either flag robocopy never exits, so start it once, at logon or startup, from Task Scheduler.
- Exit codes 0–7 mean success and **8 or higher** means failure.
- Robocopy has no backup-on-overwrite.

**Any OS: unison** (tested, one-shot). unison is two-way by design, so pin it to one direction and forbid deletes:

```bash
unison SRC DST -batch -force SRC -nodeletion DST -nodeletion SRC -noupdate SRC -nocreation SRC \
  -times -backup 'Name *' -backuploc central -backupdir /path/outside/both/roots/unison-backups -repeat 60
```

- Paths in `-force`, `-nodeletion`, `-noupdate` and `-nocreation` must be written exactly as the roots.
- Put `-backupdir` outside both SRC and DST, or unison will sync the backups too.
- `-repeat watch` needs `unison-fsmonitor`; `-repeat 60` polls instead.
- Every run reports target-only files as "skipped: would delete …" and **exits 1**. That is expected, not a failure.

## Other tools: which command, which flag deletes

| Tool | Safe | Deletes target-only files (never use here) |
|---|---|---|
| rsync | no delete flags | `--delete*`, `--del`, `--delete-excluded`; `--remove-source-files` deletes the *source* |
| rclone | `rclone copy SRC DST [--update] [--backup-dir REMOTE:path]` | `rclone sync`, `rclone bisync` |
| lsyncd | `delete = false` | default, `"startup"`, `"running"` |
| robocopy | `/E` | `/MIR`, `/PURGE` |
| unison | flags above | default two-way mode |

Verify an rclone target with `rclone check SRC DST --one-way`, which checks that every source file is in DST with the same content and ignores DST-only files. rclone was tested here local-to-local only, not against cloud remotes. It errors instead of replacing a target file with a directory, and keeps the file. Its `--backup-dir` must be on the same remote as DST and outside it.

## Verify

1. **Complete:** `rsync -a -n -i -c SRC/ DST/` prints nothing, apart from paths you excluded, newer target files under `-u`, and unresolved clashes.
2. **Nothing lost:** `safe-sync.sh` checks this on every run. When running rsync by hand, snapshot the DST file list beforehand and confirm each listed file still exists in DST or in the backup folder. Checking only that each path still exists is **not** enough, because a file replaced by a directory keeps its path.

## Expected side effects to tell the user

- Renamed or deleted files and folders in SRC stay in DST under their old names, so DST keeps growing. List candidates with `rsync -a -n -i --delete --exclude=/.sync-backups/ SRC/ DST/ | grep '^\*deleting'`. That is a dry run (`-n`), so it is safe. This list contains **both** stale old names **and** genuine target-only files, so the user picks which to remove and deletes them by hand. Never hand the whole list to `rm`.
- `.sync-backups/` accumulates until someone prunes it.
