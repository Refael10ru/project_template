---
name: install-skills
description: Use when the skills in this repository should be available in every Claude Code or Qwen Code session on this computer or on another Linux machine - installing, updating or uninstalling them in the user's home skill folders, packing them into a .tar.gz artifact, installing from such an artifact, or installing over ssh on a remote host.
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
| `--copy` | Copy instead of symlinking, for when the repo checkout won't stay on the machine. Re-run after every pull |
| `--force` | Replace a same-named skill that this repo did not install. The old one is moved to `<skills-folder>-replaced/` |
| `--uninstall` | Remove only the skills installed from this repo |

## Install on another machine (artifact)

```bash
I=.agents/skills/install-skills/scripts/install-skills.sh
bash $I --pack skills.tar.gz          # build the artifact
bash $I --remote user@host            # or: pack + ssh + install in one step
```

- **The artifact** is one top folder, `<repo-name>/`, with **`skills/`** (one visible folder per skill), `install.sh`, `AGENTS.md`, `README.md`, `LICENSE` and a `VERSION` file from `git describe`. In the repo the skills live in the hidden `.agents/skills/`; the artifact uses a visible `skills/` so they show up in a file manager.
- **On the other machine:**
  ```bash
  tar -xzf skills.tar.gz && bash <repo-name>/install.sh
  ```
  `install.sh` accepts `--dry-run`, `--force`, `--copy` and `--uninstall`.
- **What it does:** it copies the folder to `~/.local/share/agent-skills/<repo-name>/` (override with `SKILLS_STORE`), replacing an older copy, and links the skills from there. You can delete the download afterwards. Installing a newer artifact updates every session, and dead links from older layouts are replaced.
- `--from skills.tar.gz` installs straight from the archive without unpacking it first.
- **`--remote` needs** only ssh, bash, tar and gzip on the host. Put ssh options in `SKILLS_SSH`, for example `SKILLS_SSH="ssh -p 2222"`. `--copy`, `--force` and `--dry-run` are passed through.
- **Uninstall** (local or over ssh): `bash ~/.local/share/agent-skills/<repo-name>/install.sh --uninstall`

Behaviour:
- A skill of the same name that this repo did not install is **skipped**, never overwritten, unless you pass `--force`.
- Re-running is safe. Its own installs are refreshed.
- Override the target folders with `CLAUDE_SKILLS_DIR` and `AGENTS_SKILLS_DIR`. This is useful for testing against a temporary home.

After installing, restart open sessions or start a new one. Check that the skills appear by asking "What skills are available?", or with `/skills` in Qwen Code.
