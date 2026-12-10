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
bash $I --pack skills.tar.gz          # build the artifact (works from the repo or from an installed copy)
bash $I --remote user@host            # or: pack + ssh + install in one step
```

- **The artifact** is one top folder, `<repo-name>/`, holding `.agents/skills/`, `AGENTS.md`, `README.md`, `LICENSE` and a `VERSION` file (from `git describe`). The installer is inside it.
- **On a machine that only has the file:**
  ```bash
  bash <(tar -xzOf skills.tar.gz <repo-name>/.agents/skills/install-skills/scripts/install-skills.sh) --from skills.tar.gz
  ```
- **What `--from` does:** it unpacks into `~/.local/share/agent-skills/<repo-name>/` (override with `SKILLS_STORE`), replacing an older unpack, and links the skills from there. You can delete the downloaded file afterwards. Installing a newer artifact updates every session.
- **`--remote` needs** only ssh, bash, tar and gzip on the host. Put ssh options in `SKILLS_SSH`, for example `SKILLS_SSH="ssh -p 2222"`. `--copy`, `--force` and `--dry-run` are passed through.
- **Uninstall on the remote host:**
  ```bash
  ssh user@host bash .local/share/agent-skills/<repo-name>/.agents/skills/install-skills/scripts/install-skills.sh --uninstall
  ```

Behaviour:
- A skill of the same name that this repo did not install is **skipped**, never overwritten, unless you pass `--force`.
- Re-running is safe. Its own installs are refreshed.
- Override the target folders with `CLAUDE_SKILLS_DIR` and `AGENTS_SKILLS_DIR`. This is useful for testing against a temporary home.

After installing, restart open sessions or start a new one. Check that the skills appear by asking "What skills are available?", or with `/skills` in Qwen Code.
