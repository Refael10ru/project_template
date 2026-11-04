#!/usr/bin/env bash
# Per-user part of the bootstrap. setup.sh runs it as the unprivileged swarm user; you can
# also run it again yourself as that user. Installs Claude Code, herdr, the herdr<->Claude
# integration, the herdr skill, and the plugins in .claude/settings.json.
# Safe to re-run: every step skips what is already installed.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
export PATH="$HOME/.local/bin:$HOME/.herdr/bin:$PATH"

bold() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

[[ $EUID -ne 0 ]] || die "run setup-user.sh as the swarm user, not root"

# ---------------------------------------------------------------- Claude Code
bold "Claude Code ($(id -un))"
if have claude; then
  ok "already installed: $(claude --version 2>/dev/null | head -1)"
else
  curl -fsSL https://claude.ai/install.sh | bash
  have claude || die "claude not on PATH after install; add ~/.local/bin to PATH and re-run."
  ok "installed: $(claude --version | head -1)"
fi
grep -qs '.local/bin' "$HOME/.bashrc" || echo 'export PATH="$HOME/.local/bin:$HOME/.herdr/bin:$PATH"' >> "$HOME/.bashrc"

# ---------------------------------------------------------------- herdr
bold "herdr"
if have herdr; then
  ok "already installed: $(herdr --version 2>/dev/null | head -1)"
else
  curl -fsSL https://herdr.dev/install.sh | sh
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

# Pre-accept the workspace trust dialog for this checkout (worktrees live under it), so
# project settings, plugins and .mcp.json servers load without anyone clicking "trust".
CLAUDE_JSON="$HOME/.claude.json"
[[ -s "$CLAUDE_JSON" ]] || echo '{}' > "$CLAUDE_JSON"
tmp="$(mktemp)"
jq --arg p "$ROOT" '.projects[$p].hasTrustDialogAccepted = true' "$CLAUDE_JSON" > "$tmp" &&
  cat "$tmp" > "$CLAUDE_JSON" && rm -f "$tmp"
ok "trusted $ROOT"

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

# ---------------------------------------------------------------- MCP
bold "MCP servers (.mcp.json)"
if have node && [[ "$(node -p 'process.versions.node.split(".")[0]')" -ge 18 ]]; then
  ok "node $(node --version) (Playwright MCP)"
else
  warn "Node.js >= 18 not found. The Playwright MCP server (npx) won't start until you install it."
fi
if sudo -n -l /usr/local/sbin/github-mcp-stdio >/dev/null 2>&1; then
  ok "github: may launch the token-holding MCP server via sudo"
else
  warn "github: sudo rule missing; re-run 'sudo ./scripts/setup.sh'"
fi
ok "configured: $(jq -r '.mcpServers | keys | join(", ")' .mcp.json)"
