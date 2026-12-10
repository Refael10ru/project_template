# Repository rules

These rules apply to every agent working in this repo. Qwen Code reads this file directly. Claude Code reads it through `CLAUDE.md`, which imports it.

## Platform: Linux only

Skills target **Linux only**: bash, GNU coreutils/findutils, systemd, and apt or dnf for packages.
- Don't write macOS or Windows instructions, commands, tools, or notes on how to install them (Homebrew, robocopy, PowerShell, `.bat`, WSL or Git Bash workarounds).
- Don't add BSD/macOS compatibility workarounds. GNU-only options are fine.
- If a tool exists only on macOS or Windows, leave it out of the skill.
- Prefer one established Linux tool, installed from the distro (apt/dnf) and run as a systemd service where it is long-running, over hand-written loops or a survey of alternatives. Example: the sync skill teaches lsyncd, not a custom inotify loop. A bundled script is for what the tool lacks, such as a safety wrapper.
- Test everything on Linux.

## Skills must work in both Claude Code and Qwen Code

- **One folder per skill.** Each skill is self-contained in `.agents/skills/<skill-name>/`: its `SKILL.md`, plus its own `scripts/` and reference files. Qwen Code reads `.agents/skills/` natively. Nothing a skill needs lives outside its folder: no shared top-level `scripts/`, and no reaching into another skill's folder. For Claude Code, also add a per-skill symlink:
  `ln -s ../../.agents/skills/<skill-name> .claude/skills/<skill-name>`
  Claude Code documents symlinked skill folders; it does not read `.agents/skills/`. Never keep two copies of a skill.
- **Frontmatter.** Use only `name` and `description`.
  - `name`: lowercase letters, digits and hyphens, the same as the folder name.
  - `description`: starts with "Use when…", is written in the third person, says only when to use the skill, and stays under 1024 characters.
  - No tool-permission fields. Claude reads `allowed-tools` and Qwen reads `allowedTools`, and each ignores the other's spelling.
  - No client-specific fields, such as Claude's `context`/`agent`/`model` or Qwen's `priority`, unless the skill is meant for that client only.
- **Body.** Keep the body client-neutral.
  - Describe actions ("run in a shell", "read the file"), not tool names, since `Bash`/`Read` and `run_shell_command`/`read_file` differ between clients.
  - Don't use `${CLAUDE_SKILL_DIR}` or `$QWEN_SKILL_ROOT`. Both clients tell the model "Base directory for this skill: …", so refer to bundled files as paths relative to the skill's base directory.
  - Run bundled scripts through their interpreter (`bash scripts/x.sh`, `python3 scripts/x.py`), never by bare path, because executable bits can be lost.
- **Instruction files.** Rules for agents go in this file (`AGENTS.md`). `CLAUDE.md` only imports it, and there is no separate `QWEN.md`.

## How a skill gets written

1. **Search first.** Check the existing skills: `.agents/skills/`, the client's built-in skills and plugins, and the user's skill catalog. If one fits, use or extend it instead of adding a new one.
2. **Baseline test.** Before writing anything, give a fresh agent, without the skill, realistic tasks for the topic. Record exactly what it gets wrong.
3. **Research and reproduce.** Use official docs and man pages as sources. Run every command, flag and config the skill recommends in a scratch directory, including the edge cases. Anything that could not be run here (for example a cloud service without credentials) is labelled in the skill as "from documentation, not run here".
4. **Write the skill** to fix the failures recorded in step 2. Include one runnable example, a quick-reference table and the pitfalls. Put reusable logic in `scripts/` and test it.
5. **Check with the skill.** Re-run the same tasks with the skill loaded. Fix any gaps and repeat until it passes.
6. **Commit and push** the skill folder and its `.claude/skills/` symlink together.

## Installing skills on the host machine

To make the repo's skills available in every local Claude Code and Qwen Code session, run:
`bash .agents/skills/install-skills/scripts/install-skills.sh`
See that skill's `SKILL.md` for the options.

## Work in parallel

Agents may, and should, split independent work across parallel sub-agents (forks or subagents: the Agent tool in Claude Code, subagents in Qwen Code) instead of doing it in sequence. Examples: writing two skills at once, running baseline and with-skill tests, researching several tools.
- **One owner per folder.** Each parallel agent works only in its own skill folder, or its own scratch directory, so two agents never edit the same file.
- **The coordinator edits shared files.** Only the coordinating agent edits files the skills share (`AGENTS.md`, `README.md`, `.claude/skills/` symlinks), and it commits once the parallel work is back.
- **Test agents start fresh.** An agent that runs a baseline test gets no skill text and no hints about the expected answer; that is what makes the baseline valid.
- **Don't parallelise dependent steps.** Writing a skill waits for its baseline results, and its with-skill check waits for the written skill.
