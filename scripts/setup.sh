#!/usr/bin/env bash
# Bootstrap a Linux sandbox (Debian/Ubuntu or any glibc distro, incl. WSL2) for this template.
#
#   sudo ./scripts/setup.sh                  # token from $GITHUB_PERSONAL_ACCESS_TOKEN or a prompt
#   sudo ./scripts/setup.sh --token-file F   # read the token from F (F is shredded afterwards)
#
# Runs as root and:
#   1. creates the unprivileged user that runs the swarm ($SWARM_USER, default "swarm")
#      and a separate user that holds the GitHub token (ghmcp);
#   2. stores the GitHub token root-only and installs a sudo-gated MCP launcher, so agents
#      can *use* GitHub through MCP but can never read the token;
#   3. runs scripts/setup-user.sh as $SWARM_USER (Claude Code, herdr, plugins).
# Safe to re-run.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWARM_USER="${SWARM_USER:-swarm}"
SECRETS_USER=ghmcp
SECRETS_DIR=/etc/project-template
TOKEN_FILE="$SECRETS_DIR/github-token"
LAUNCHER=/usr/local/sbin/github-mcp-stdio
SUDOERS=/etc/sudoers.d/project-template-github-mcp
MCP_SERVER=/usr/local/bin/github-mcp-server

bold() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

[[ "$(uname -s)" == "Linux" ]] || die "This script supports Linux only (uname: $(uname -s))."
if [[ $EUID -ne 0 ]]; then
  have sudo || die "run as root"
  exec sudo -E "$0" "$@"
fi

token_src=""
while (($#)); do
  case "$1" in
    --token-file) token_src="$2"; shift 2 ;;
    *) die "unknown argument: $1" ;;
  esac
done

# ---------------------------------------------------------------- prerequisites
bold "Prerequisites"
need=()
for bin in git curl jq sudo setpriv visudo tar; do have "$bin" || need+=("$bin"); done
if ((${#need[@]})); then
  have apt-get || die "install these first: ${need[*]}"
  apt-get update -qq
  apt-get install -y -qq git curl jq sudo util-linux tar
fi
ok "git, curl, jq, sudo, setpriv, tar"

# ---------------------------------------------------------------- users
bold "Users"
if ! id "$SWARM_USER" >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash "$SWARM_USER"
fi
# The swarm user must not be able to become root or another user, or the isolation is gone.
for g in sudo wheel admin docker lxd; do
  if id -nG "$SWARM_USER" | tr ' ' '\n' | grep -qx "$g"; then
    gpasswd -d "$SWARM_USER" "$g" >/dev/null
    warn "removed $SWARM_USER from group $g"
  fi
done
ok "$SWARM_USER (runs the agents, no general sudo)"

if ! id "$SECRETS_USER" >/dev/null 2>&1; then
  useradd --system --no-create-home --home-dir /nonexistent --shell /usr/sbin/nologin "$SECRETS_USER"
fi
ok "$SECRETS_USER (runs the GitHub MCP server, holds the token in memory)"

# ---------------------------------------------------------------- GitHub token
bold "GitHub token (root-only)"
install -d -o root -g root -m 0700 "$SECRETS_DIR"
token=""
if [[ -n "$token_src" ]]; then
  token="$(tr -d '[:space:]' < "$token_src")"
  shred -u "$token_src" 2>/dev/null || rm -f "$token_src"
elif [[ -n "${GITHUB_PERSONAL_ACCESS_TOKEN:-}" ]]; then
  token="$GITHUB_PERSONAL_ACCESS_TOKEN"
elif [[ -s "$TOKEN_FILE" ]]; then
  ok "keeping existing $TOKEN_FILE"
elif [[ -t 0 ]]; then
  read -rsp "  GitHub fine-grained PAT (input hidden, empty to skip): " token; echo
fi
if [[ -n "$token" ]]; then
  (umask 077; printf '%s' "$token" > "$TOKEN_FILE")
  chown root:root "$TOKEN_FILE"; chmod 0600 "$TOKEN_FILE"
  ok "stored in $TOKEN_FILE (root:root 0600)"
fi
unset token GITHUB_PERSONAL_ACCESS_TOKEN
[[ -s "$TOKEN_FILE" ]] || warn "no token stored; the github MCP server will fail until you re-run with one"

# ---------------------------------------------------------------- GitHub MCP server
bold "GitHub MCP server (local, stdio)"
if [[ ! -x "$MCP_SERVER" ]]; then
  case "$(uname -m)" in
    x86_64) arch=x86_64 ;; aarch64|arm64) arch=arm64 ;; *) die "unsupported arch $(uname -m)" ;;
  esac
  tmpd="$(mktemp -d)"
  curl -fsSL -o "$tmpd/s.tgz" \
    "https://github.com/github/github-mcp-server/releases/latest/download/github-mcp-server_Linux_${arch}.tar.gz"
  tar -xzf "$tmpd/s.tgz" -C "$tmpd" github-mcp-server
  install -o root -g root -m 0755 "$tmpd/github-mcp-server" "$MCP_SERVER"
  rm -rf "$tmpd"
fi
ok "$($MCP_SERVER --version 2>/dev/null | head -1 || echo installed) at $MCP_SERVER"

# Root-owned copy, so agents editing the repo copy can't change what sudo runs.
install -o root -g root -m 0755 "$ROOT/scripts/github-mcp-stdio" "$LAUNCHER"
ok "launcher $LAUNCHER"

tmp="$(mktemp)"
cat > "$tmp" <<EOF
# project_template: let the swarm start the GitHub MCP server (and nothing else) as root.
# The empty "" means no arguments are allowed.
Defaults!$LAUNCHER !requiretty, env_reset
$SWARM_USER ALL=(root) NOPASSWD: $LAUNCHER ""
EOF
visudo -cqf "$tmp" || die "generated sudoers file is invalid"
install -o root -g root -m 0440 "$tmp" "$SUDOERS"; rm -f "$tmp"
ok "sudo rule $SUDOERS"

# ---------------------------------------------------------------- repo for the swarm user
bold "Project checkout for $SWARM_USER"
WORKDIR="$ROOT"
if ! runuser -u "$SWARM_USER" -- test -w "$ROOT/.git"; then
  WORKDIR="$(getent passwd "$SWARM_USER" | cut -d: -f6)/$(basename "$ROOT")"
  if [[ ! -d "$WORKDIR" ]]; then
    cp -a "$ROOT" "$WORKDIR"
    rm -f "$WORKDIR/.env"
  fi
  chown -R "$SWARM_USER:" "$WORKDIR"
  ok "copied to $WORKDIR ($SWARM_USER can't write $ROOT)"
else
  ok "$ROOT is writable by $SWARM_USER"
fi
runuser -u "$SWARM_USER" -- git config --global --add safe.directory "$WORKDIR" || true

# ---------------------------------------------------------------- per-user tools
runuser -l "$SWARM_USER" -c "cd '$WORKDIR' && ./scripts/setup-user.sh"

bold "Done"
cat <<EOF
  Next:
    sudo -iu $SWARM_USER
    cd $WORKDIR
    herdr                      # open herdr; this pane becomes the coordinator
    ./scripts/swarm.sh up      # inside herdr: create worktrees + worker panes
EOF
