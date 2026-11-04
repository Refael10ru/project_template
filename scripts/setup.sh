#!/usr/bin/env bash
# Bootstrap a Linux machine (Debian/Ubuntu or any glibc distro, incl. WSL2) for this template:
#   Claude Code CLI, herdr, herdr<->Claude integration, plugins from .claude/settings.json,
#   and a sanity check of the MCP servers in .mcp.json.
# Safe to re-run: every step skips what is already installed.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

bold() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

[[ "$(uname -s)" == "Linux" ]] || die "This script supports Linux only (uname: $(uname -s))."

# ---------------------------------------------------------------- prerequisites
bold "Prerequisites"
missing=()
for bin in git curl jq; do have "$bin" || missing+=("$bin"); done
if ((${#missing[@]})); then
  if have apt-get; then
    warn "Installing missing packages with apt: ${missing[*]}"
    SUDO=""; [[ $EUID -ne 0 ]] && SUDO="sudo"
    $SUDO apt-get update -qq && $SUDO apt-get install -y -qq "${missing[@]}"
  else
    die "Install these first: ${missing[*]}"
  fi
fi
ok "git, curl, jq"

if have node && [[ "$(node -p 'process.versions.node.split(".")[0]')" -ge 18 ]]; then
  ok "node $(node --version) (needed for the Playwright MCP server)"
else
  warn "Node.js >= 18 not found. The Playwright MCP server (npx) will not start until you install it."
fi

# ---------------------------------------------------------------- Claude Code
bold "Claude Code"
if have claude; then
  ok "already installed: $(claude --version 2>/dev/null | head -1)"
else
  curl -fsSL https://claude.ai/install.sh | bash
  export PATH="$HOME/.local/bin:$PATH"
  have claude || die "claude not on PATH after install; add ~/.local/bin to PATH and re-run."
  ok "installed: $(claude --version | head -1)"
fi

# ---------------------------------------------------------------- herdr
bold "herdr"
if have herdr; then
  ok "already installed: $(herdr --version 2>/dev/null | head -1)"
else
  curl -fsSL https://herdr.dev/install.sh | sh
  export PATH="$HOME/.local/bin:$HOME/.herdr/bin:$PATH"
  have herdr || die "herdr not on PATH after install; check the installer output and re-run."
  ok "installed: $(herdr --version 2>/dev/null | head -1)"
fi

# Lets herdr detect Claude Code state (idle / blocked / working) via hooks.
if herdr integration install claude >/dev/null 2>&1; then
  ok "herdr integration for Claude Code installed"
else
  warn "'herdr integration install claude' failed; run it manually (see 'herdr integration --help')."
fi

# Teaches every Claude session the herdr CLI (agent/pane/workspace commands).
if have npx; then
  if npx -y skills add herdrdev/herdr --skill herdr -g >/dev/null 2>&1; then
    ok "herdr agent skill installed globally"
  else
    warn "Could not install the herdr skill; run: npx skills add herdrdev/herdr --skill herdr -g"
  fi
fi

# ---------------------------------------------------------------- unattended mode
# Swarm agents run with bypassPermissions (see scripts/swarm.sh), because in a sandbox nobody
# is there to approve edits. Pre-accept the one-time "bypass permissions" warning dialog,
# otherwise every new pane would stop on it.
bold "Unattended (sandbox) mode"
USER_SETTINGS="$HOME/.claude/settings.json"
mkdir -p "$HOME/.claude"
[[ -s "$USER_SETTINGS" ]] || echo '{}' > "$USER_SETTINGS"
tmp="$(mktemp)"
jq '.skipDangerousModePermissionPrompt = true' "$USER_SETTINGS" > "$tmp" && mv "$tmp" "$USER_SETTINGS"
ok "skipDangerousModePermissionPrompt=true in $USER_SETTINGS"

# Claude Code refuses bypass mode as root unless IS_SANDBOX=1. herdr panes start login
# shells, so put it in the shell profile where every pane inherits it.
if [[ $EUID -eq 0 ]]; then
  export IS_SANDBOX=1
  for rc in "$HOME/.bashrc" "$HOME/.profile"; do
    grep -qs '^export IS_SANDBOX=1' "$rc" || echo 'export IS_SANDBOX=1  # project_template: allow Claude bypass mode as root' >> "$rc"
  done
  ok "running as root: IS_SANDBOX=1 added to ~/.bashrc and ~/.profile"
fi

# ---------------------------------------------------------------- plugins
bold "Claude Code plugins (from .claude/settings.json)"
# Registering the marketplace explicitly matters on fresh machines: it is otherwise only
# added after the first interactive session.
claude plugin marketplace add anthropics/claude-plugins-official >/dev/null 2>&1 || true
claude plugin marketplace update claude-plugins-official >/dev/null 2>&1 || true

jq -r '.enabledPlugins | to_entries[] | select(.value == true) | .key' .claude/settings.json |
while read -r plugin; do
  if claude plugin install "$plugin" --scope project -y >/dev/null 2>&1; then
    ok "$plugin"
  else
    warn "$plugin failed; retry with: claude plugin install $plugin --scope project"
  fi
done

# ---------------------------------------------------------------- MCP / secrets
bold "MCP servers (.mcp.json)"
[[ -f .env ]] && { set -a; source .env; set +a; }
if [[ -n "${GITHUB_PERSONAL_ACCESS_TOKEN:-}" ]]; then
  ok "GITHUB_PERSONAL_ACCESS_TOKEN is set"
else
  warn "GITHUB_PERSONAL_ACCESS_TOKEN is not set. Copy .env.example to .env, fill it in, and 'source .env'."
fi
ok "configured: $(jq -r '.mcpServers | keys | join(", ")' .mcp.json)"

bold "Done"
cat <<'EOF'
  Next:
    herdr                      # open herdr; this pane becomes the coordinator
    ./scripts/swarm.sh up      # inside herdr: create worktrees + worker panes
EOF
