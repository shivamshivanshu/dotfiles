"""Route agent status and alerts to local WezTerm or trusted SSH attachments."""

import json
import os
import shutil
import socket
import subprocess
import time
from pathlib import Path
from typing import NamedTuple

TMUX = shutil.which("tmux") or "tmux"
MONITOR = Path.home() / ".tmux/plugins/tmux-agent-monitor/bin/agent-monitor"
CLIENT = (
    "#{pid} #{@am_epoch} #{client_created} #{client_pid} #{client_name} #{client_tty} "
    "#{?#{client_termtype},#{m/r:^WezTerm( |$),#{client_termtype}},unknown}"
)


class Client(NamedTuple):
    server: str
    epoch: str
    created: int
    pid: int
    tty: str


def output(*args: str) -> str:
    return subprocess.run(args, check=True, capture_output=True, text=True, timeout=3).stdout


def clients() -> dict[Client, str]:
    rows = output(TMUX, "list-clients", "-f", "#{==:#{client_control_mode},0}", "-F", CLIENT)
    result = {}
    for row in rows.splitlines():
        server, epoch, created, pid, name, tty, term = row.split(" ", 6)
        if epoch and name == tty and term in ("1", "unknown"):
            result[Client(server, epoch, int(created), int(pid), tty)] = term
    return result


def processes() -> dict[int, tuple[int, str]]:
    parents = {}
    for line in output("ps", "-Ao", "pid=,ppid=,comm=").splitlines():
        pid, parent, command = line.split(None, 2)
        parents[int(pid)] = (int(parent), os.path.basename(command))
    return parents


def transport(pid: int, parents: dict[int, tuple[int, str]]) -> str:
    for _ in range(32):
        if pid not in parents:
            break
        pid, command = parents[pid]
        if command in ("wezterm-gui", "sshd", "sshd-session", "mosh-server"):
            return command
    return ""


def local_ttys() -> set[str]:
    if not shutil.which("wezterm"):
        return set()
    try:
        panes = json.loads(output("wezterm", "cli", "--no-auto-start", "list", "--format", "json"))
    except (OSError, ValueError, subprocess.SubprocessError):
        return set()
    if not isinstance(panes, list):
        return set()
    return {p["tty_name"] for p in panes if isinstance(p, dict) and isinstance(p.get("tty_name"), str)}


def targets() -> set[Client]:
    attached = clients()
    if not attached:
        return set()
    parents = processes()
    local, remote = set(), set()
    trusted = socket.gethostname().split(".")[0] in {
        "sshivans-mucs",
    }
    for client in attached:
        source = transport(client.pid, parents)
        if source == "wezterm-gui":
            local.add(client)
        elif trusted and source in ("sshd", "sshd-session"):
            remote.add(client)

    # The SSH client can attach before tmux receives the terminal's XTVERSION reply.
    for _ in range(10):
        if not any(attached.get(c) == "unknown" for c in remote):
            break
        time.sleep(0.2)
        attached = clients()
    verified = {c for c in remote if attached.get(c) == "1"}
    if local:
        ttys = local_ttys()
        verified.update(c for c in local if c.tty in ttys)
    return verified


def subscribe(client: Client, *args: str) -> bool:
    if client not in clients():
        return False
    command = [str(MONITOR), "--server", client.server, "--epoch", client.epoch, *args, "--client", client.tty]
    return subprocess.run(command, check=False, timeout=5, capture_output=True).returncode == 0


def reconcile() -> None:
    if os.getenv("TMUX_AGENT_DESK_AUTO") == "0" or not os.getenv("TMUX") or not MONITOR.is_file():
        return
    claimed = False
    for client in sorted(targets()):
        if not subscribe(client, "wezterm", "detail"):
            continue
        if not claimed:
            claimed = subscribe(client, "alerts", "on", "--confirm-hooks")


if __name__ == "__main__":
    try:
        reconcile()
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
