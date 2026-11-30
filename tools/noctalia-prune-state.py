#!/usr/bin/env python3
"""Opt-in safe pruner for redundant-equal keys in ~/.local/state/noctalia/settings.toml.

Defaults to --dry-run. With --apply:
  - Refuses if a 'noctalia' process is running unless --force is supplied
  - Writes a timestamped backup of settings.toml before modifying anything
  - Prunes ONLY keys whose value strictly equals 10-dotfiles.toml (never removes
    user GUI overrides or machine-local state like [location], [wallpaper.*],
    [lockscreen_widgets], or [bar.default.monitor.*])
  - Verifies round-trip TOML validity and exact effective-config equivalence
    before atomically replacing settings.toml
"""

from __future__ import annotations

import argparse
import copy
import datetime as dt
import json
import os
import shutil
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path
from typing import Any


def strict_equal(a: Any, b: Any) -> bool:
    if type(a) is not type(b):
        return False
    if isinstance(a, list):
        return len(a) == len(b) and all(strict_equal(x, y) for x, y in zip(a, b))
    if isinstance(a, dict):
        return a.keys() == b.keys() and all(strict_equal(a[k], b[k]) for k in a)
    return bool(a == b)


def deep_merge(base: dict[str, Any], overlay: dict[str, Any]) -> dict[str, Any]:
    merged = copy.deepcopy(base)
    for k, v in overlay.items():
        if isinstance(v, dict) and isinstance(merged.get(k), dict):
            merged[k] = deep_merge(merged[k], v)
        else:
            merged[k] = copy.deepcopy(v)
    return merged


def is_noctalia_running() -> bool:
    proc = Path("/proc")
    if proc.is_dir():
        for entry in proc.iterdir():
            if not entry.name.isdigit():
                continue
            try:
                comm = (entry / "comm").read_text(encoding="utf-8", errors="ignore").strip()
            except OSError:
                continue
            if comm == "noctalia":
                return True
        return False
    res = subprocess.run(["pgrep", "-x", "noctalia"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return res.returncode == 0


def _toml_key(part: str) -> str:
    if part and part.isascii() and all(ch.isalnum() or ch in "-_" for ch in part):
        return part
    return json.dumps(part, ensure_ascii=False)


def _toml_value(val: Any) -> str:
    if isinstance(val, bool):
        return "true" if val else "false"
    if isinstance(val, int):
        return str(val)
    if isinstance(val, float):
        if val != val:
            return "nan"
        if val == float("inf"):
            return "inf"
        if val == float("-inf"):
            return "-inf"
        return repr(val)
    if isinstance(val, str):
        return json.dumps(val, ensure_ascii=False)
    if isinstance(val, (dt.datetime, dt.date, dt.time)):
        return val.isoformat()
    if isinstance(val, list):
        return "[" + ", ".join(_toml_value(item) for item in val) + "]"
    if isinstance(val, dict):
        items = ", ".join(f"{_toml_key(k)} = {_toml_value(v)}" for k, v in val.items())
        return "{ " + items + " }"
    raise TypeError(f"Unsupported TOML value type: {type(val).__name__}")


def _is_array_of_tables(val: Any) -> bool:
    return isinstance(val, list) and len(val) > 0 and all(isinstance(item, dict) for item in val)


def dumps_toml(data: dict[str, Any]) -> str:
    lines: list[str] = []

    def emit_table(table: dict[str, Any], path: tuple[str, ...]) -> None:
        scalars: list[tuple[str, Any]] = []
        subtables: list[tuple[str, dict[str, Any]]] = []
        aot_items: list[tuple[str, list[dict[str, Any]]]] = []

        for k, v in table.items():
            if isinstance(v, dict):
                subtables.append((k, v))
            elif _is_array_of_tables(v):
                aot_items.append((k, v))
            else:
                scalars.append((k, v))

        if path and (scalars or (not subtables and not aot_items)):
            if lines and lines[-1] != "":
                lines.append("")
            header = ".".join(_toml_key(p) for p in path)
            lines.append(f"[{header}]")

        for k, v in scalars:
            lines.append(f"{_toml_key(k)} = {_toml_value(v)}")

        for k, items in aot_items:
            aot_header = ".".join(_toml_key(p) for p in path + (k,))
            for item in items:
                if lines and lines[-1] != "":
                    lines.append("")
                lines.append(f"[[{aot_header}]]")
                emit_table(item, ())

        for k, sub in subtables:
            emit_table(sub, path + (k,))

    emit_table(data, ())
    return "\n".join(lines) + "\n"


def prune_equal(
    state_obj: dict[str, Any],
    base_obj: dict[str, Any],
    effective_config_obj: dict[str, Any],
    prefix: tuple[str, ...] = (),
) -> tuple[dict[str, Any], list[str]]:
    pruned: dict[str, Any] = {}
    removed_keys: list[str] = []

    for k, state_val in state_obj.items():
        path = prefix + (k,)
        in_base = k in base_obj
        in_eff = k in effective_config_obj

        if isinstance(state_val, dict):
            if in_base and isinstance(base_obj[k], dict) and in_eff and isinstance(effective_config_obj[k], dict):
                sub_pruned, sub_removed = prune_equal(state_val, base_obj[k], effective_config_obj[k], path)
                removed_keys.extend(sub_removed)
                # Drop table only if pruning emptied it (preserve pre-existing empty tables).
                if sub_pruned or not state_val:
                    pruned[k] = sub_pruned
            else:
                pruned[k] = copy.deepcopy(state_val)
        else:
            if (
                in_base
                and in_eff
                and not isinstance(base_obj[k], dict)
                and strict_equal(state_val, base_obj[k])
                and strict_equal(state_val, effective_config_obj[k])
            ):
                removed_keys.append(".".join(_toml_key(p) for p in path))
            else:
                pruned[k] = copy.deepcopy(state_val)

    return pruned, removed_keys


def load_toml(path: Path) -> dict[str, Any]:
    try:
        with path.open("rb") as fh:
            return tomllib.load(fh)
    except tomllib.TOMLDecodeError as exc:
        print(f"ERROR: invalid TOML in {path}: {exc}", file=sys.stderr)
        sys.exit(1)
    except OSError as exc:
        print(f"ERROR: cannot read {path}: {exc}", file=sys.stderr)
        sys.exit(1)


def main() -> int:
    xdg_config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    xdg_state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")

    parser = argparse.ArgumentParser(
        description="Safely prune keys from Noctalia settings.toml that strictly equal 10-dotfiles.toml."
    )
    parser.add_argument("--config-dir", type=Path, default=xdg_config / "noctalia")
    parser.add_argument("--base-file", type=Path, default=None)
    parser.add_argument("--state-file", type=Path, default=xdg_state / "noctalia" / "settings.toml")
    mode_group = parser.add_mutually_exclusive_group()
    mode_group.add_argument("--dry-run", action="store_true", help="Preview keys that would be pruned (default)")
    mode_group.add_argument("--apply", action="store_true", help="Write backup and prune redundant-equal keys")
    parser.add_argument(
        "--force",
        action="store_true",
        help="Allow --apply even if a noctalia process is currently running",
    )
    args = parser.parse_args()

    apply_mode = bool(args.apply)
    base_file = args.base_file or (args.config_dir / "10-dotfiles.toml")

    if not base_file.exists():
        print(f"ERROR: base config not found: {base_file}", file=sys.stderr)
        return 2
    if not args.state_file.exists():
        print(f"INFO: state file not found; nothing to prune: {args.state_file}")
        return 0

    running = is_noctalia_running()
    if running:
        if apply_mode and not args.force:
            print(
                "ERROR: noctalia process is currently running; in-memory state may overwrite edits. "
                "Stop noctalia first or re-run with --apply --force.",
                file=sys.stderr,
            )
            return 1
        print(
            "WARN: noctalia process appears to be running; stop noctalia before applying so in-memory state does not write back.",
            file=sys.stderr,
        )

    base_data = load_toml(base_file)
    effective_config = copy.deepcopy(base_data)
    if args.config_dir.is_dir():
        for dropin in sorted(args.config_dir.glob("*.toml")):
            if dropin.resolve() == base_file.resolve():
                continue
            if dropin.name > base_file.name:
                effective_config = deep_merge(effective_config, load_toml(dropin))

    state_data = load_toml(args.state_file)
    pruned_data, removed_keys = prune_equal(state_data, base_data, effective_config)

    if not removed_keys:
        print(f"INFO: 0 redundant-equal keys found in {args.state_file}.")
        return 0

    prefix = "PRUNE" if apply_mode else "DRY-RUN PRUNE"
    for key in removed_keys:
        print(f"  {prefix} {key}")
    print(f"Total redundant-equal keys: {len(removed_keys)}")

    if not apply_mode:
        print("Dry-run only (no files modified). Re-run with --apply to prune these keys.")
        return 0

    rendered = dumps_toml(pruned_data)
    try:
        reparsed = tomllib.loads(rendered)
    except tomllib.TOMLDecodeError as exc:
        print(f"ERROR: internal serialization verification failed: {exc}", file=sys.stderr)
        return 1

    before_effective = deep_merge(effective_config, state_data)
    after_effective = deep_merge(effective_config, reparsed)
    if not strict_equal(before_effective, after_effective):
        print("ERROR: pruned state changed effective configuration; aborting without write.", file=sys.stderr)
        return 1

    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    backup_path = args.state_file.with_name(f"{args.state_file.name}.bak.{stamp}")
    shutil.copy2(args.state_file, backup_path)
    print(f"Backup written: {backup_path}")

    fd, tmp_name = tempfile.mkstemp(prefix=".settings-prune.", dir=str(args.state_file.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(rendered)
        shutil.copymode(args.state_file, tmp_name)
        os.replace(tmp_name, args.state_file)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise

    print(f"Updated {args.state_file} (pruned {len(removed_keys)} redundant-equal key(s)).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
