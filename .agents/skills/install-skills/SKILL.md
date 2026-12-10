---
name: install-skills
description: Use when the skills in this repository should be available in every local Claude Code or Qwen Code session on this computer, not just inside the repo - installing, updating, reinstalling or uninstalling them into the user's home skill folders, or when a repo skill is missing in another project.
---

# Install this repo's skills on the host machine

The repo keeps one folder per skill in `.agents/skills/<name>/`. The installer links each folder into the personal skill folders that both clients read:

| Client | Personal skill folder |
|---|---|
| Claude Code | `~/.claude/skills/<name>` |
| Qwen Code | `~/.agents/skills/<name>`, read natively (as well as `~/.qwen/skills`) |

Run it from the repository root, through `bash`:

```bash
bash .agents/skills/install-skills/scripts/install-skills.sh --dry-run   # preview
bash .agents/skills/install-skills/scripts/install-skills.sh             # install (symlinks)
```

| Option | Effect |
|---|---|
| (none) | Symlink each skill. `git pull` in the repo then updates every session; re-run only to pick up newly added skills |
| `--copy` | Copy instead of symlinking (Windows Git Bash without Developer Mode, or a machine where the repo won't stay). Re-run after every pull |
| `--force` | Replace a same-named skill that this repo did not install. The old one is moved to `<skills-folder>-replaced/` |
| `--uninstall` | Remove only the skills installed from this repo |

Behaviour:
- A skill of the same name that this repo did not install is **skipped**, never overwritten, unless you pass `--force`.
- Re-running is safe. Its own installs are refreshed.
- Override the target folders with `CLAUDE_SKILLS_DIR` and `AGENTS_SKILLS_DIR`. This is useful for testing against a temporary home.

After installing, restart open sessions or start a new one. Check that the skills appear by asking "What skills are available?", or with `/skills` in Qwen Code.

Native Windows without bash isn't covered by this script. Use WSL or Git Bash.
