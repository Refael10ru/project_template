# project_template

A starter repo for running **Claude Code agent swarms on [herdr](https://github.com/herdrdev/herdr)**, the terminal multiplexer for AI coding agents. One coordinator agent plans the work and hands tasks to worker agents. Each worker runs in its own herdr pane and its own git worktree. The template comes with a curated set of Claude Code plugins and MCP servers already configured.

> Supported OS: **Linux**, including WSL2.
> Built for **disposable sandboxes**: agents run unattended with permission checks bypassed (see [Notes and caveats](#notes-and-caveats)).

## Quickstart

```bash
git clone <this-repo> my-project && cd my-project
sudo ./scripts/setup.sh                   # asks for your GitHub PAT (hidden), installs everything
sudo -iu swarm                            # the swarm never runs as root
cd ~/my-project                           # setup prints the exact path
herdr                                     # open herdr, then inside its first pane:
./scripts/swarm.sh up                     # start the workers and the coordinator
```

Non-interactive sandbox setup: `sudo ./scripts/setup.sh --token-file /path/to/pat`. The file is shredded after it's read.

The first pane becomes the **coordinator**. Tell it what you want built. It splits the goal into tasks, sends them to the workers, waits for review and tests, and merges the results.

## Architecture

```mermaid
flowchart LR
  you([You]) <--> coord
  subgraph herdr["herdr workspace (one pane per agent)"]
    coord["coordinator<br/>main checkout"]
    i1["impl-1<br/>.worktrees/impl-1"]
    i2["impl-2<br/>.worktrees/impl-2"]
    rev["reviewer<br/>APPROVE / CHANGES"]
    tst["tester<br/>PASS / FAIL"]
  end
  coord -- "herdr agent prompt" --> i1 & i2
  i1 & i2 -- "commits on swarm/&lt;name&gt;" --> rev & tst
  rev & tst -- "herdr agent read" --> coord
  coord -- "git merge --no-ff" --> main[(your branch)]
```

| Piece | What it does |
|---|---|
| **herdr** | Holds every agent in a pane and tracks whether it's working, idle or blocked. Agents talk to each other through `herdr agent prompt`, `herdr agent wait --until idle` and `herdr agent read`, not by polling. |
| **Git worktrees** | Each worker gets `.worktrees/<name>` on branch `swarm/<name>`, so parallel agents never overwrite each other's files. Only the coordinator merges into your branch. |
| **Roles** (`.claude/agents/*.md`) | Each pane runs `claude --agent <role>`, so its role prompt, model and rules come from the matching file. |
| **Quality gate** | A branch merges only after `reviewer` returns `VERDICT: APPROVE` and `tester` returns `RESULT: PASS`. |

### Roles

| Role | Model | Job |
|---|---|---|
| `coordinator` | opus | Plans, dispatches, gates and merges. The only agent you talk to. |
| `implementer` | sonnet | Builds one scoped task in its worktree with TDD, then commits. Never pushes. |
| `reviewer` | opus | Reads the branch diff and reports bugs, security issues and scope creep. Edits nothing. |
| `tester` | sonnet | Runs lint, types and tests, plus Playwright browser checks for UI changes. Edits nothing. |

## GitHub token isolation

Agents run unattended with permission checks bypassed, so anything their OS user can read, they can read too: environment variables, `.env` files, `~/.config`. Claude Code deny rules can't stop `env` or `cat`. So the token never lives where the agents' user can reach it:

```mermaid
flowchart LR
  A["Claude agent<br/>user: swarm"] -- "sudo -n github-mcp-stdio<br/>(no args allowed)" --> L["launcher<br/>root, clean env"]
  L -- "reads" --> T[("/etc/project-template/github-token<br/>root:root 0600")]
  L -- "setpriv → exec" --> S["github-mcp-server stdio<br/>user: ghmcp, token in env"]
  S -- "MCP over stdio" --> A
  S -- "HTTPS" --> GH[(GitHub API)]
```

- **`swarm`** runs herdr and every agent. It has no general sudo and isn't in the `sudo`, `docker` or `lxd` groups (setup removes it from them).
- **The single sudo rule** lets `swarm` run `/usr/local/sbin/github-mcp-stdio` with no arguments. sudo resets the environment, so tricks like `LD_PRELOAD` don't carry through. The launcher is a root-owned copy of `scripts/github-mcp-stdio`, so editing the repo version does nothing until root reinstalls it.
- **`ghmcp`** is a system user with no login. The token exists only in its server process's environment, and `swarm` can't read another user's `/proc/<pid>/environ`. The token is never passed on a command line.
- **`swarm.sh`** won't run as root. It also unsets `GITHUB_PERSONAL_ACCESS_TOKEN`, `GITHUB_TOKEN` and `GH_TOKEN` if they leak into its shell.

Verified on Linux as the `swarm` user: reading the token file, `sudo cat`, sudo with extra arguments, and reading the server's environ were all refused, while Claude Code still connected to the `github` MCP server.

Agents can still *use* GitHub with whatever the token allows. Give the fine-grained PAT access to only the repos the swarm needs and a short expiry. To rotate it, re-run `sudo ./scripts/setup.sh --token-file new-pat`.

## What gets installed

`sudo ./scripts/setup.sh` is idempotent: it skips anything already installed, so you can re-run it. It does the system steps as root, then runs `scripts/setup-user.sh` as `swarm`.

| Tool | How |
|---|---|
| Users `swarm` and `ghmcp`, token store, sudo rule | See [GitHub token isolation](#github-token-isolation) |
| GitHub MCP server | Release binary from `github/github-mcp-server`, at `/usr/local/bin/github-mcp-server` |
| Claude Code CLI | Native installer (`curl -fsSL https://claude.ai/install.sh \| bash`) |
| herdr | `curl -fsSL https://herdr.dev/install.sh \| sh` |
| herdr ↔ Claude hooks | `herdr integration install claude`, so herdr can tell when Claude is idle or blocked |
| herdr agent skill | `npx skills add herdrdev/herdr --skill herdr -g`, which teaches every Claude session the herdr CLI |
| Plugins | Every plugin in `.claude/settings.json` → `enabledPlugins`, installed at project scope |

### Plugins (from `anthropics/claude-plugins-official`)

| Plugin | Why it's here |
|---|---|
| `superpowers` | Brainstorm → plan → TDD → review workflow skills that suit coordinator/worker swarms |
| `code-review`, `pr-review-toolkit` | Multi-angle review of diffs and PRs |
| `security-guidance` | Security warnings while code is being edited |
| `commit-commands` | `/commit`, `/commit-push-pr` and related commands |
| `feature-dev` | Guided workflow for building a feature end to end |
| `frontend-design` | Better-designed UI output |
| `code-simplifier` | Cleanup pass on code that already works |
| `plugin-dev` | For writing your own plugins, skills and hooks |
| `claude-md-management` | Keeps `CLAUDE.md` accurate as the project changes |

To add or remove a plugin, edit `enabledPlugins` and re-run `./scripts/setup.sh`.

### MCP servers (`.mcp.json`)

| Server | Use | Auth |
|---|---|---|
| `github` | Issues, PRs, code search | Local stdio server started through the sudo launcher. The token is root-only and agents never see it |
| `context7` | Up-to-date library docs | None. For higher rate limits, add `"headers": {"Authorization": "Bearer ${CONTEXT7_API_KEY}"}` |
| `playwright` | Browser automation for the tester | None. Needs Node.js 18 or newer |

These are pre-approved through `enabledMcpjsonServers` in `.claude/settings.json`. Setup also pre-accepts the workspace trust dialog for the checkout, so worker panes don't stop on it.

## Running a swarm

```bash
./scripts/swarm.sh up                     # default: impl-1, impl-2, reviewer, tester
SWARM_WORKERS="api:implementer ui:implementer reviewer:reviewer tester:tester" \
  ./scripts/swarm.sh up                   # custom names and roles
./scripts/swarm.sh status                 # herdr agents + git worktrees
./scripts/swarm.sh down                   # stop workers, remove worktrees (keeps swarm/* branches)
./scripts/swarm.sh down --purge           # also delete swarm/* branches
```

Environment knobs: `SWARM_WORKERS`, `SWARM_BASE` (the branch worktrees start from; defaults to the current branch), `SWARM_PERMISSION_MODE` (default `bypassPermissions`) and `SWARM_START_TIMEOUT_MS`.

## Adding a new role

1. Create `.claude/agents/<role>.md` with `name`, `description` and `model` frontmatter, then the role's instructions.
2. Commit it. Worktrees are checkouts, so a worker only sees role files that are committed.
3. Add `<name>:<role>` to `SWARM_WORKERS`, and tell the coordinator about the new role in `.claude/agents/coordinator.md`.

## Repo layout

```
.claude/
  agents/            coordinator, implementer, reviewer, tester
  settings.json      plugins, marketplaces, MCP approvals, permission allowlist
.mcp.json            github, context7, playwright
scripts/
  setup.sh           root bootstrap: users, token store, sudo rule, GitHub MCP server
  setup-user.sh      per-user tools: Claude Code, herdr, plugins (runs as swarm)
  github-mcp-stdio   token-holding MCP launcher (installed root-owned to /usr/local/sbin)
  swarm.sh           herdr swarm up / status / down
```

## Notes and caveats

- **Sandbox only, fully unattended.** Every agent, the coordinator included, runs with `--permission-mode bypassPermissions`, so nothing waits for you to approve edits or commands. That is only safe on a disposable machine: a container or VM, ideally with network limited to what the agents need. For that reason setup sets `skipDangerousModePermissionPrompt: true` in the `swarm` user's `~/.claude/settings.json`, so new panes don't stop on the one-time warning dialog.
- To get approval prompts back, for example on your laptop, run `SWARM_PERMISSION_MODE=acceptEdits ./scripts/swarm.sh up` (or `default`). Workers then show as **blocked** in herdr until you approve in their pane.
- Never `export` a GitHub token in the `swarm` user's shell or put one in a `.env` file. Either would undo the isolation.
- Edits to `.claude/` or `.mcp.json` reach workers only once they're committed, because worktrees check out HEAD. `swarm.sh up` warns about uncommitted changes there.
- `swarm.sh` reads the new pane's id from the JSON that `herdr pane split` prints. If a future herdr release changes that output, update `pane_id_from_json`.

## License

See [LICENSE](LICENSE).
