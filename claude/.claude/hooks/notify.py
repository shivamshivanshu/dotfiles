#!/usr/bin/env python3
"""Forward existing tmux-notify registrations to tmux-agent-monitor."""

from __future__ import annotations

import os
from pathlib import Path
import sys


def monitor_directory() -> Path | None:
    override = os.environ.get("TMUX_AGENT_MONITOR_DIR")
    if override is not None:
        directory = Path(override)
        return directory if directory.is_absolute() else None
    home = Path(os.environ.get("HOME", ""))
    if not home.is_absolute():
        return None
    plugin = home / ".tmux/plugins/tmux-agent-monitor"
    return plugin if plugin.is_dir() else home / "shivam/tmux-agent-monitor"


def main() -> None:
    try:
        directory = monitor_directory()
        if directory is None:
            return
        hook = directory / "bin/agent-monitor-hook"
        if hook.is_file() and os.access(hook, os.R_OK):
            os.execv(sys.executable, [sys.executable, "-IS", str(hook), *sys.argv[1:]])
    except OSError:
        pass


if __name__ == "__main__":
    main()
