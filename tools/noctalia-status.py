#!/usr/bin/env python3
"""Read-only Noctalia 2-layer configuration shadow analyzer.

Compares ~/.config/noctalia/10-dotfiles.toml against any alphabetically later
~/.config/noctalia/*.toml drop-ins and ~/.local/state/noctalia/settings.toml,
classifying each dotfiles-managed key as:
  - active
  - redundant-equal
  - overridden-by-state
  - overridden-by-config / redundant-equal-in-config
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import tomllib
from pathlib import Path
from typing import Any


def _format_key_part(part: str) -> str:
    if not part or any(ch in part for ch in ". \t\"'"):
        return json.dumps(part)
    return part


def flatten_toml(data: dict[str, Any], prefix: tuple[str, ...] = ()) -> dict[tuple[str, ...], Any]:
    out: dict[tuple[str, ...], Any] = {}
    for key, value in data.items():
        path = prefix + (key,)
        if isinstance(value, dict):
            if not value:
                out[path] = {}
            else:
                out.update(flatten_toml(value, path))
        else:
            out[path] = value
    return out


def format_path(path: tuple[str, ...]) -> str:
    return ".".join(_format_key_part(p) for p in path)


def strict_equal(a: Any, b: Any) -> bool:
    if type(a) is not type(b):
        return False
    if isinstance(a, list):
        return len(a) == len(b) and all(strict_equal(x, y) for x, y in zip(a, b))
    if isinstance(a, dict):
        return a.keys() == b.keys() and all(strict_equal(a[k], b[k]) for k in a)
    return bool(a == b)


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

    parser = argparse.ArgumentParser(description="Inspect Noctalia 2-layer config shadowing.")
    parser.add_argument("--config-dir", type=Path, default=xdg_config / "noctalia")
    parser.add_argument("--base-file", type=Path, default=None)
    parser.add_argument("--state-file", type=Path, default=xdg_state / "noctalia" / "settings.toml")
    parser.add_argument("--json", action="store_true", dest="as_json", help="Emit JSON output")
    parser.add_argument("--all", action="store_true", dest="show_all", help="List active keys too")
    args = parser.parse_args()

    base_file = args.base_file or (args.config_dir / "10-dotfiles.toml")
    if not base_file.exists():
        msg = f"Noctalia dotfiles base config not present: {base_file}"
        if args.as_json:
            print(json.dumps({"present": False, "base_file": str(base_file), "message": msg}, indent=2))
        else:
            print(f"  INFO {msg}")
        return 0

    base_data = load_toml(base_file)
    base_flat = flatten_toml(base_data)

    later_dropins: list[Path] = []
    if args.config_dir.is_dir():
        for candidate in sorted(args.config_dir.glob("*.toml")):
            if candidate.resolve() == base_file.resolve():
                continue
            if candidate.name > base_file.name:
                later_dropins.append(candidate)

    later_flat: dict[tuple[str, ...], tuple[Any, str]] = {}
    for dropin in later_dropins:
        parsed = load_toml(dropin)
        for k, v in flatten_toml(parsed).items():
            later_flat[k] = (v, dropin.name)

    state_flat: dict[tuple[str, ...], Any] = {}
    state_present = args.state_file.exists()
    if state_present:
        state_flat = flatten_toml(load_toml(args.state_file))

    entries: list[dict[str, Any]] = []
    counts = {
        "active": 0,
        "redundant-equal": 0,
        "overridden-by-state": 0,
        "overridden-by-config": 0,
    }

    for path in sorted(base_flat.keys()):
        base_val = base_flat[path]
        dotted = format_path(path)
        source = base_file.name
        effective_val = base_val
        lower_value = later_flat.get(path, (base_val, base_file.name))[0]

        if path in state_flat:
            state_val = state_flat[path]
            effective_val = state_val
            source = args.state_file.name
            if strict_equal(lower_value, state_val):
                status = "redundant-equal"
            else:
                status = "overridden-by-state"
        elif path in later_flat:
            drop_val, drop_name = later_flat[path]
            effective_val = drop_val
            source = drop_name
            if strict_equal(base_val, drop_val):
                status = "redundant-equal"
            else:
                status = "overridden-by-config"
        else:
            status = "active"

        counts[status] += 1
        entries.append(
            {
                "key": dotted,
                "status": status,
                "base": base_val,
                "without_state": lower_value,
                "effective": effective_val,
                "source": source,
            }
        )

    if args.as_json:
        print(
            json.dumps(
                {
                    "present": True,
                    "base_file": str(base_file),
                    "state_file": str(args.state_file),
                    "state_present": state_present,
                    "later_dropins": [str(p) for p in later_dropins],
                    "counts": counts,
                    "entries": entries,
                },
                indent=2,
                default=str,
            )
        )
        return 0

    print(
        f"  Summary ({base_file.name} vs {args.state_file.name if state_present else 'no state file'}): "
        f"active={counts['active']}, redundant-equal={counts['redundant-equal']}, "
        f"overridden-by-state={counts['overridden-by-state']}, "
        f"overridden-by-config={counts['overridden-by-config']}"
    )

    for entry in entries:
        st = entry["status"]
        if st == "active" and not args.show_all:
            continue
        if st == "overridden-by-state" or st == "overridden-by-config":
            lower = ""
            if st == "overridden-by-state" and not strict_equal(entry["base"], entry["without_state"]):
                lower = f", without state={entry['without_state']!r}"
            print(
                f"  {st:<20} {entry['key']} "
                f"(base={entry['base']!r}{lower}, effective={entry['effective']!r} from {entry['source']})"
            )
        else:
            print(f"  {st:<20} {entry['key']} ({entry['source']})")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
