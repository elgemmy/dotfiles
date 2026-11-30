#!/usr/bin/env python3
"""Read-only diff of curated portable keys in editor settings.seed.json vs live settings.json.

Supports JSONC (// comments, /* ... */ block comments, and trailing commas)
without mutating any files.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path
from typing import Any


EDITOR_TARGETS = {
    "vscode": ("configs/editors/vscode/settings.seed.json", "Code/User/settings.json"),
    "cursor": ("configs/editors/cursor/settings.seed.json", "Cursor/User/settings.json"),
    "zed": ("configs/editors/zed/settings.seed.json", "zed/settings.json"),
}


def strip_jsonc(text: str) -> str:
    """Strip // and /* */ comments and trailing commas while preserving strings."""
    no_comments: list[str] = []
    i = 0
    n = len(text)
    in_string = False
    escape = False

    while i < n:
        ch = text[i]
        if in_string:
            no_comments.append(ch)
            if escape:
                escape = False
            elif ch == "\\":
                escape = True
            elif ch == '"':
                in_string = False
            i += 1
            continue

        if ch == '"':
            in_string = True
            no_comments.append(ch)
            i += 1
        elif ch == "/" and i + 1 < n and text[i + 1] == "/":
            i += 2
            while i < n and text[i] != "\n":
                i += 1
        elif ch == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                if text[i] == "\n":
                    no_comments.append("\n")
                i += 1
            i += 2
        else:
            no_comments.append(ch)
            i += 1

    cleaned = "".join(no_comments)

    # Remove trailing commas before } or ] outside strings.
    out: list[str] = []
    in_string = False
    escape = False
    m = len(cleaned)
    i = 0
    while i < m:
        ch = cleaned[i]
        if in_string:
            out.append(ch)
            if escape:
                escape = False
            elif ch == "\\":
                escape = True
            elif ch == '"':
                in_string = False
            i += 1
            continue

        if ch == '"':
            in_string = True
            out.append(ch)
            i += 1
        elif ch == ",":
            j = i + 1
            while j < m and cleaned[j] in " \t\r\n":
                j += 1
            if j < m and cleaned[j] in "}]":
                i += 1
                continue
            out.append(ch)
            i += 1
        else:
            out.append(ch)
            i += 1

    return "".join(out)


def load_jsonc(path: Path) -> dict[str, Any]:
    raw = path.read_text(encoding="utf-8")
    data = json.loads(strip_jsonc(raw))
    if not isinstance(data, dict):
        raise ValueError(f"Expected top-level JSON object in {path}")
    return data


def strict_equal(left: Any, right: Any) -> bool:
    if type(left) is not type(right):
        return False
    if isinstance(left, list):
        return len(left) == len(right) and all(strict_equal(a, b) for a, b in zip(left, right))
    if isinstance(left, dict):
        return left.keys() == right.keys() and all(strict_equal(left[key], right[key]) for key in left)
    return left == right


def diff_curated(seed: dict[str, Any], live: dict[str, Any]) -> list[dict[str, Any]]:
    results: list[dict[str, Any]] = []
    for key in sorted(seed.keys()):
        seed_val = seed[key]
        if key not in live:
            results.append({"key": key, "status": "MISSING_IN_LIVE", "seed": seed_val, "live": None})
        elif strict_equal(live[key], seed_val):
            results.append({"key": key, "status": "MATCH", "seed": seed_val, "live": live[key]})
        else:
            results.append({"key": key, "status": "DIFF", "seed": seed_val, "live": live[key]})
    return results


def main() -> int:
    default_repo = Path(__file__).resolve().parent.parent
    xdg_config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")

    parser = argparse.ArgumentParser(
        description="Diff curated portable keys in editor settings.seed.json vs live settings.json."
    )
    parser.add_argument(
        "--editor",
        action="append",
        choices=sorted(EDITOR_TARGETS.keys()),
        help="Editor to inspect (repeatable; defaults to all)",
    )
    parser.add_argument("--repo-root", type=Path, default=default_repo)
    parser.add_argument("--config-home", type=Path, default=xdg_config)
    parser.add_argument("--all", action="store_true", dest="show_all", help="Also print matching keys")
    parser.add_argument("--json", action="store_true", dest="as_json", help="Emit JSON report")
    args = parser.parse_args()

    editors = args.editor or list(EDITOR_TARGETS.keys())
    report: dict[str, Any] = {}
    parse_errors = 0

    for editor in editors:
        seed_rel, live_rel = EDITOR_TARGETS[editor]
        seed_path = args.repo_root / seed_rel
        live_path = args.config_home / live_rel

        if not seed_path.exists():
            report[editor] = {"status": "seed-missing", "seed_path": str(seed_path), "live_path": str(live_path)}
            continue
        try:
            seed_data = load_jsonc(seed_path)
        except Exception as exc:
            print(f"ERROR: failed to parse seed {seed_path}: {exc}", file=sys.stderr)
            parse_errors += 1
            continue

        if not live_path.exists():
            report[editor] = {
                "status": "live-missing",
                "seed_path": str(seed_path),
                "live_path": str(live_path),
                "curated_keys": len(seed_data),
            }
            continue

        try:
            live_data = load_jsonc(live_path)
        except Exception as exc:
            print(f"ERROR: failed to parse live {live_path}: {exc}", file=sys.stderr)
            parse_errors += 1
            continue

        diffs = diff_curated(seed_data, live_data)
        counts = {
            "MATCH": sum(1 for d in diffs if d["status"] == "MATCH"),
            "DIFF": sum(1 for d in diffs if d["status"] == "DIFF"),
            "MISSING_IN_LIVE": sum(1 for d in diffs if d["status"] == "MISSING_IN_LIVE"),
        }
        report[editor] = {
            "status": "compared",
            "seed_path": str(seed_path),
            "live_path": str(live_path),
            "counts": counts,
            "keys": diffs,
        }

    if args.as_json:
        print(json.dumps(report, indent=2))
        return 1 if parse_errors else 0

    for editor, info in report.items():
        st = info["status"]
        if st == "seed-missing":
            print(f"[{editor}] SKIP seed not found: {info['seed_path']}")
        elif st == "live-missing":
            print(f"[{editor}] MISSING live settings.json ({info['live_path']}); {info['curated_keys']} curated key(s) would be seeded")
        else:
            c = info["counts"]
            print(
                f"[{editor}] match={c['MATCH']} diff={c['DIFF']} missing_in_live={c['MISSING_IN_LIVE']} "
                f"({info['live_path']})"
            )
            for item in info["keys"]:
                if item["status"] == "MATCH" and not args.show_all:
                    continue
                if item["status"] == "DIFF":
                    print(f"  DIFF            {item['key']}: seed={item['seed']!r} live={item['live']!r}")
                elif item["status"] == "MISSING_IN_LIVE":
                    print(f"  MISSING_IN_LIVE {item['key']}: seed={item['seed']!r}")
                else:
                    print(f"  MATCH           {item['key']}")

    return 1 if parse_errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
