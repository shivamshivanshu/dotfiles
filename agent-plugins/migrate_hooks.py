"""Remove legacy notification hooks after verifying the tmux-notify plugin."""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
from tempfile import NamedTemporaryFile

CONFIGS = {
    "claude": ("CLAUDE_CONFIG_DIR", "settings.json"),
    "codex": ("CODEX_HOME", "hooks.json"),
}


def unique_keys(pairs: list[tuple[str, object]]) -> dict:
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError("duplicate JSON key")
    return result


def keep_hook(hook: dict, commands: set[str]) -> bool:
    if not isinstance(hook, dict) or not isinstance(hook.get("type"), str):
        raise ValueError("invalid hook")
    if hook["type"] != "command":
        return True
    if not isinstance(hook.get("command"), str):
        raise ValueError("invalid command hook")
    return hook["command"] not in commands


def migrate(config: dict, plugin: dict) -> dict:
    if not isinstance(config, dict) or not isinstance(config.get("hooks", {}), dict):
        raise ValueError("expected a settings object with an optional hooks object")
    if "hooks" not in config:
        return config
    events = {}
    for event, groups in config["hooks"].items():
        if not isinstance(groups, list):
            raise ValueError(f"expected a list of {event} hook groups")
        remaining = []
        for group in groups:
            if (
                not isinstance(group, dict)
                or not isinstance(group.get("hooks"), list)
                or not isinstance(group.get("matcher", ""), str)
            ):
                raise ValueError(f"invalid {event} hook group")
            commands = {
                hook["command"]
                for registered in plugin["hooks"].get(event, [])
                if registered.get("matcher") == group.get("matcher")
                for hook in registered["hooks"]
            }
            kept = [hook for hook in group["hooks"] if keep_hook(hook, commands)]
            if kept or not group["hooks"]:
                remaining.append({**group, "hooks": kept})
        if remaining or not groups:
            events[event] = remaining
    return {**config, "hooks": events}


def migrate_file(path: Path, plugin: dict) -> None:
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"expected a regular file at {path}")
    original = path.read_bytes()
    config = json.loads(original, object_pairs_hook=unique_keys)
    updated = migrate(config, plugin)
    if updated == config:
        print(f"No legacy notification hooks in {path}")
        return
    content = json.dumps(updated, indent=2, ensure_ascii=False, allow_nan=False) + "\n"
    with NamedTemporaryFile(dir=path.parent, prefix=path.name + ".bak.", delete=False) as backup:
        backup.write(original)
    print(f"Backup saved to {backup.name}")
    with NamedTemporaryFile(dir=path.parent, mode="w", encoding="utf-8", delete=False) as tmp:
        try:
            tmp.write(content)
            tmp.flush()
            if path.is_symlink() or path.read_bytes() != original:
                raise ValueError(f"{path} changed during migration")
            os.replace(tmp.name, path)
        finally:
            Path(tmp.name).unlink(missing_ok=True)
    print(f"Removed legacy notification hooks from {path}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("agent", choices=CONFIGS)
    agent = parser.parse_args().agent
    variable, filename = CONFIGS[agent]
    directory = Path(os.environ.get(variable) or Path.home() / f".{agent}")
    plugin = Path(__file__).parent / agent / "hooks/hooks.json"
    try:
        migrate_file(directory / filename, json.loads(plugin.read_bytes()))
    except (ValueError, OSError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
