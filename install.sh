#!/usr/bin/env bash
# Install the Atheist Hook.
#
# Two modes:
#   ./install.sh                          # Claude Code PostToolUse hook (default)
#   ./install.sh /path/to/hook.py         # Claude hook from a custom path
#   ./install.sh --precommit REPO [REPO…] # runtime-agnostic git pre-commit detector
#
# Claude mode:
#   1. Copies atheist_hook.py to ~/.claude/hooks/
#   2. Adds the PostToolUse hook entry to ~/.claude/settings.local.json
#
# Pre-commit mode (works in ANY repo / ANY AI runtime / manual commits):
#   1. Copies atheist_precommit.py into each REPO/.git/hooks/
#   2. Installs/chains a pre-commit hook that runs it (preserves any existing hook)
#   Advisory by default; export ATHEIST_BLOCK=1 or ATHEIST_BLOCK_NEW=1 to enforce.
#
# Uninstall:
#   Claude: remove the hook entry from settings.local.json + delete the hook file.
#   Pre-commit: restore .git/hooks/pre-commit.prev (if present) or remove the hook.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

# ── Pre-commit mode ──────────────────────────────────────────────────────────
if [ "${1:-}" = "--precommit" ]; then
    shift
    if [ "$#" -eq 0 ]; then
        echo "usage: ./install.sh --precommit REPO [REPO…]" >&2
        exit 2
    fi
    SRC="$HERE/atheist_precommit.py"
    [ -f "$SRC" ] || { echo "missing $SRC" >&2; exit 2; }
    for REPO in "$@"; do
        if [ ! -d "$REPO/.git" ]; then
            echo "skip $REPO (not a git repo)" >&2
            continue
        fi
        HOOKS="$REPO/.git/hooks"
        mkdir -p "$HOOKS"
        cp "$SRC" "$HOOKS/atheist_precommit.py"
        chmod +x "$HOOKS/atheist_precommit.py"
        DET="$HOOKS/atheist_precommit.py"
        if [ -f "$HOOKS/pre-commit" ] && grep -q "atheist_precommit" "$HOOKS/pre-commit"; then
            echo "✓ $REPO: already installed"
            continue
        fi
        if [ -f "$HOOKS/pre-commit" ]; then
            cp "$HOOKS/pre-commit" "$HOOKS/pre-commit.prev"
            cat > "$HOOKS/pre-commit" <<EOF
#!/bin/bash
# Atheist god-file detector chained after the previous pre-commit hook.
bash "$HOOKS/pre-commit.prev" || exit \$?
python3 "$DET"
EOF
        else
            cat > "$HOOKS/pre-commit" <<EOF
#!/bin/bash
# Atheist god-file detector (advisory; ATHEIST_BLOCK=1 / ATHEIST_BLOCK_NEW=1 to enforce).
python3 "$DET"
EOF
        fi
        chmod +x "$HOOKS/pre-commit"
        echo "✓ $REPO: pre-commit god-file detector installed"
    done
    echo ""
    echo "Advisory by default. To enforce, set in the repo environment:"
    echo "  ATHEIST_BLOCK=1      # block any staged god file (>500 lines)"
    echo "  ATHEIST_BLOCK_NEW=1  # block only new god-files / growth past 500"
    exit 0
fi

# ── Claude Code mode (default) ───────────────────────────────────────────────
HOOK_SOURCE="${1:-$HERE/atheist_hook.py}"
HOOK_DIR="$HOME/.claude/hooks"
HOOK_DEST="$HOOK_DIR/atheist_hook.py"
SETTINGS="$HOME/.claude/settings.local.json"

mkdir -p "$HOOK_DIR"
cp "$HOOK_SOURCE" "$HOOK_DEST"
chmod +x "$HOOK_DEST"
echo "Installed hook to $HOOK_DEST"

if [ ! -f "$SETTINGS" ]; then
    echo '{}' > "$SETTINGS"
    echo "Created $SETTINGS"
fi

if grep -q "atheist_hook" "$SETTINGS" 2>/dev/null; then
    echo "Hook already registered in $SETTINGS — skipping"
    exit 0
fi

python3 - "$SETTINGS" "$HOOK_DEST" <<'PYEOF'
import json
import sys

settings_path = sys.argv[1]
hook_path = sys.argv[2]

with open(settings_path) as f:
    settings = json.load(f)

hooks = settings.setdefault("hooks", {})
post_hooks = hooks.setdefault("PostToolUse", [])

target = None
for entry in post_hooks:
    matcher = entry.get("matcher", "")
    if "Write" in matcher and "Edit" in matcher:
        target = entry
        break

if target is None:
    target = {"matcher": "Write|Edit", "hooks": []}
    post_hooks.append(target)

hook_list = target.setdefault("hooks", [])

for h in hook_list:
    if "atheist_hook" in h.get("command", ""):
        print("Hook already in hooks list — skipping")
        sys.exit(0)

hook_list.append({
    "type": "command",
    "command": f"python3 {hook_path}",
    "timeout": 5,
    "statusMessage": "God file check...",
})

with open(settings_path, "w") as f:
    json.dump(settings, f, indent=2)
    f.write("\n")

print(f"Registered hook in {settings_path}")
PYEOF

echo ""
echo "Done! The Atheist Hook is active."
echo ""
echo "Configuration (via environment variables):"
echo "  ATHEIST_WARN_LINES=400   # soft warning threshold"
echo "  ATHEIST_HARD_LINES=500   # hard warning threshold"
echo "  ATHEIST_SKIP_DIRS=node_modules:.next:vendor:__pycache__:.git:dist:build"
echo "  ATHEIST_SKIP_EXTS=.json:.lock:.svg:.xml:.csv:.jsonl:.log:.html:.css:.md:.txt:.yaml:.yml:.toml"
echo ""
echo "Restart Claude Code for the hook to take effect."
