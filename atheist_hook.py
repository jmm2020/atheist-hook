#!/usr/bin/env python3
"""The Atheist Hook — fighting the proliferation of God Files.

A Claude Code PostToolUse hook that fires after every Write or Edit and
checks whether the touched file exceeds a configurable line-count
threshold.  When it does, it injects a context warning that nudges the
AI toward extraction — before the file becomes unmaintainable.

Thresholds (configurable via environment variables):
  ATHEIST_WARN_LINES  — soft warning    (default 400)
  ATHEIST_HARD_LINES  — strong warning  (default 500)
  ATHEIST_SKIP_DIRS   — colon-separated dirs to skip (default: node_modules:.next:vendor:__pycache__:.git)
  ATHEIST_SKIP_EXTS   — colon-separated extensions to skip (default: .json:.lock:.svg:.xml:.csv:.jsonl:.log:.html:.css)

Hook event: PostToolUse  (matcher: Write|Edit)
Reads tool_input JSON from stdin (Claude Code hook protocol).
"""

import json
import os
import sys

# ── Config ────────────────────────────────────────────────────────────────

WARN_LINES = int(os.environ.get("ATHEIST_WARN_LINES", "400"))
HARD_LINES = int(os.environ.get("ATHEIST_HARD_LINES", "500"))
SKIP_DIRS = set(
    os.environ.get(
        "ATHEIST_SKIP_DIRS",
        "node_modules:.next:vendor:__pycache__:.git:dist:build",
    ).split(":")
)
SKIP_EXTENSIONS = set(
    os.environ.get(
        "ATHEIST_SKIP_EXTS",
        ".json:.lock:.svg:.xml:.csv:.jsonl:.log:.html:.css:.md:.txt:.yaml:.yml:.toml",
    ).split(":")
)


# ── Main ──────────────────────────────────────────────────────────────────


def main():
    try:
        raw = sys.stdin.read()
        if not raw.strip():
            return

        data = json.loads(raw)
        tool_input = data.get("tool_input", {})
        file_path = tool_input.get("file_path", "")

        if not file_path:
            return

        # Skip non-code files and excluded directories
        _, ext = os.path.splitext(file_path)
        if ext.lower() in SKIP_EXTENSIONS:
            return

        parts = file_path.replace("\\", "/").split("/")
        if any(p in SKIP_DIRS for p in parts):
            return

        # Skip if file doesn't exist (write may have failed)
        if not os.path.isfile(file_path):
            return

        # Count lines
        try:
            with open(file_path, "r", encoding="utf-8", errors="replace") as f:
                line_count = sum(1 for _ in f)
        except (OSError, UnicodeDecodeError):
            return

        if line_count <= WARN_LINES:
            return

        # Build the warning
        rel_path = file_path
        # Try to make path relative to cwd
        cwd = os.getcwd()
        if file_path.startswith(cwd + "/"):
            rel_path = file_path[len(cwd) + 1 :]

        if line_count > HARD_LINES:
            severity = "GOD FILE DETECTED"
            msg = (
                f"WARNING {severity}: `{rel_path}` is {line_count} lines (limit: {HARD_LINES}).\n"
                f"  This file MUST be decomposed. Extract cohesive blocks into separate modules.\n"
                f"  Rule of thumb: each module should have ONE clear responsibility under {HARD_LINES} lines."
            )
        else:
            severity = "God file warning"
            msg = (
                f"NOTE {severity}: `{rel_path}` is {line_count} lines (soft limit: {WARN_LINES}).\n"
                f"  Consider extracting before it grows further. Prevention > refactoring."
            )

        # Output as hook context injection
        result = {
            "continue": True,
            "suppressOutput": True,
            "hookSpecificOutput": {
                "hookEventName": "PostToolUse",
                "action": "context_injection",
                "additionalContext": msg,
            },
        }
        print(json.dumps(result))

    except Exception:
        # Hooks must never crash the pipeline
        pass


if __name__ == "__main__":
    main()
