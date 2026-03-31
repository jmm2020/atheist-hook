#!/usr/bin/env bash
# Install the Atheist Hook into Claude Code settings.
#
# Usage:
#   ./install.sh                     # install to default location
#   ./install.sh /path/to/hook.py    # install from custom path
#
# What it does:
#   1. Copies atheist_hook.py to ~/.claude/hooks/ (or uses provided path)
#   2. Adds the PostToolUse hook entry to ~/.claude/settings.local.json
#
# Uninstall:
#   Remove the hook entry from ~/.claude/settings.local.json
#   Delete ~/.claude/hooks/atheist_hook.py

set -euo pipefail

HOOK_SOURCE="${1:-$(dirname "$0")/atheist_hook.py}"
HOOK_DIR="$HOME/.claude/hooks"
HOOK_DEST="$HOOK_DIR/atheist_hook.py"
SETTINGS="$HOME/.claude/settings.local.json"

# ── Copy hook ────────────────────────────────────────────────────────────

mkdir -p "$HOOK_DIR"
cp "$HOOK_SOURCE" "$HOOK_DEST"
chmod +x "$HOOK_DEST"
echo "Installed hook to $HOOK_DEST"

# ── Update settings ──────────────────────────────────────────────────────

if [ ! -f "$SETTINGS" ]; then
    echo '{}' > "$SETTINGS"
    echo "Created $SETTINGS"
fi

# Check if hook is already installed
if grep -q "atheist_hook" "$SETTINGS" 2>/dev/null; then
    echo "Hook already registered in $SETTINGS — skipping"
    exit 0
fi

# Use python3 to safely merge the hook entry into settings JSON
python3 - "$SETTINGS" "$HOOK_DEST" <<'PYEOF'
import json
import sys

settings_path = sys.argv[1]
hook_path = sys.argv[2]

with open(settings_path) as f:
    settings = json.load(f)

hooks = settings.setdefault("hooks", {})
post_hooks = hooks.setdefault("PostToolUse", [])

# Find existing Write|Edit matcher or create one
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

# Check if already present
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
