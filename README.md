# project_template

Agent skills for **Linux** that work in both **Claude Code** and **Qwen Code**.

- `.agents/skills/<name>/` — one folder per skill (`SKILL.md` + its own scripts). Qwen Code reads this natively.
- `.claude/skills/<name>` — symlinks to the above, for Claude Code.
- `AGENTS.md` — repo rules for agents. Qwen Code reads it directly; Claude Code reads it through `CLAUDE.md`.

## Skills

| Skill | Use when |
|---|---|
| `sync-dirs-keep-target-files` | Continuous one-way directory sync with lsyncd + a no-delete rsync wrapper; files only in the target are never lost |
| `devicehub-devices` | Finding, locking, adb-connecting, rebooting and releasing Android devices on a DeviceHub farm; full REST endpoint reference and a local test server |
| `install-skills` | Installing this repo's skills into `~/.claude/skills` and `~/.agents/skills` for all local sessions |

## Install on your machine

```bash
git clone https://github.com/refael10ru/project_template.git
cd project_template
bash .agents/skills/install-skills/scripts/install-skills.sh
```

Skills are installed as symlinks, so `git pull` keeps them up to date.

To install on another Linux machine, build an archive with `--pack skills.tar.gz`, then on that machine run `tar -xzf skills.tar.gz && bash project_template/install.sh`. Or push straight over ssh with `--remote user@host`. See `.agents/skills/install-skills/SKILL.md`.
