#!/usr/bin/env python3
"""The Atheist pre-commit hook — runtime-agnostic God File detector.

Unlike atheist_hook.py (a Claude-Code-only PostToolUse hook), this runs as a
git pre-commit hook in ANY repo, under ANY AI runtime (Claude Code, Hermes,
Codex, ...) or manual commits. It checks the STAGED version of each code file
against line-count thresholds and warns — or optionally blocks — to stop
god-file proliferation at the commit boundary.

Thresholds / skips share the atheist_hook.py convention (env-configurable):
  ATHEIST_WARN_LINES   soft warning            (default 400)
  ATHEIST_HARD_LINES   hard "GOD FILE" warning (default 500)
  ATHEIST_SKIP_DIRS    colon-separated dirs    (default node_modules:.next:vendor:__pycache__:.git:dist:build)
  ATHEIST_SKIP_EXTS    colon-separated exts    (default .json:.lock:.svg:.xml:.csv:.jsonl:.log:.html:.css:.md:.txt:.yaml:.yml:.toml)

Blocking policy (default: advisory, exit 0 — matches the warn-don't-block hook):
  ATHEIST_BLOCK=1      block the commit if ANY staged code file > HARD_LINES.
  ATHEIST_BLOCK_NEW=1  block only NEW god-files / growth: a staged file that
                       crosses from <= HARD (at HEAD) to > HARD. Legacy god-files
                       still warn but do not block, so existing repos stay committable.

Stdlib only. Never crashes the commit on an internal error (advisory by default).
"""

import os
import subprocess
import sys

WARN_LINES = int(os.environ.get("ATHEIST_WARN_LINES", "400"))
HARD_LINES = int(os.environ.get("ATHEIST_HARD_LINES", "500"))
SKIP_DIRS = set(
    os.environ.get(
        "ATHEIST_SKIP_DIRS",
        "node_modules:.next:vendor:__pycache__:.git:dist:build",
    ).split(":")
)
SKIP_EXTS = set(
    os.environ.get(
        "ATHEIST_SKIP_EXTS",
        ".json:.lock:.svg:.xml:.csv:.jsonl:.log:.html:.css:.md:.txt:.yaml:.yml:.toml",
    ).split(":")
)


def _on(name: str) -> bool:
    return os.environ.get(name, "0").strip().lower() in ("1", "true", "yes", "on")


def _git(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", *args], capture_output=True, text=True, errors="replace")


def _skip(path: str) -> bool:
    _, ext = os.path.splitext(path)
    if ext.lower() in SKIP_EXTS:
        return True
    parts = path.replace("\\", "/").split("/")
    return any(p in SKIP_DIRS for p in parts)


def _staged_files() -> list:
    r = _git("diff", "--cached", "--name-only", "--diff-filter=ACM")
    return [f for f in r.stdout.splitlines() if f.strip()]


def _line_count(blob: str) -> int:
    return len(blob.splitlines())


def _staged_lines(path: str):
    r = _git("show", f":{path}")
    if r.returncode != 0:
        return None
    return _line_count(r.stdout)


def _head_lines(path: str) -> int:
    r = _git("show", f"HEAD:{path}")
    if r.returncode != 0:
        return 0  # new file (no HEAD version)
    return _line_count(r.stdout)


def main() -> int:
    block = _on("ATHEIST_BLOCK")
    block_new = _on("ATHEIST_BLOCK_NEW")

    soft, hard, new_hard = [], [], []
    for path in _staged_files():
        if _skip(path):
            continue
        n = _staged_lines(path)
        if n is None:
            continue
        if n > HARD_LINES:
            hard.append((path, n))
            if _head_lines(path) <= HARD_LINES:
                new_hard.append((path, n, _head_lines(path)))
        elif n > WARN_LINES:
            soft.append((path, n))

    out = sys.stderr
    for path, n in soft:
        out.write(
            f"\U0001f440 God file warning: `{path}` is {n} lines (soft limit {WARN_LINES}). "
            f"Consider extracting before it grows further. Prevention > refactoring.\n"
        )
    for path, n in hard:
        out.write(
            f"\u26a0\ufe0f  GOD FILE DETECTED: `{path}` is {n} lines (limit {HARD_LINES}). "
            f"Decompose into single-responsibility modules.\n"
        )

    if block and hard:
        out.write("Atheist: commit blocked (ATHEIST_BLOCK=1; god files staged).\n")
        return 1
    if block_new and new_hard:
        for path, n, h in new_hard:
            out.write(
                f"\u26d4 Atheist: `{path}` grew from {h} to {n} lines (past {HARD_LINES}). "
                f"New god-file / growth blocked (ATHEIST_BLOCK_NEW=1).\n"
            )
        return 1
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:
        # A detector must never break the commit pipeline on its own error.
        sys.exit(0)
