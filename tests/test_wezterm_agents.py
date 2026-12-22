import os
import runpy
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[1] / "tmux/.config/tmux/wezterm-agents.py"


class AttachmentTest(unittest.TestCase):
    def enroll(self, parent: str, *, host: str = "sshivans-mucs", term: str = "1",
               tty: str = "/dev/pts/1", replacement: bool = False, offline_gui: bool = False) -> list[list[str]]:
        commands = []
        reads = 0

        def run(args, **kwargs):
            nonlocal reads
            result = ""
            if args[0] == "tmux":
                reads += 1
                kind = term
                if term == "delayed":
                    kind = "unknown" if reads == 1 else "1"
                pid = 99 if replacement and reads > 1 else 22
                result = f"111 epoch 100 {pid} /dev/pts/1 /dev/pts/1 {kind}\n"
                if offline_gui:
                    result += "111 epoch 101 32 /dev/pts/2 /dev/pts/2 1\n"
            elif args[0] == "ps":
                result = f"22 21 tmux: client\n21 20 -zsh\n20 1 {parent}\n32 31 tmux\n31 1 wezterm-gui\n"
            elif args[0] == "wezterm":
                if offline_gui:
                    raise subprocess.CalledProcessError(1, args)
                result = '[{"tty_name":"' + tty + '"}]'
            else:
                self.assertEqual(args[0], str(monitor))
                commands.append(args[5:])
            return subprocess.CompletedProcess(args, 0, stdout=result)

        with tempfile.TemporaryDirectory() as home:
            monitor = Path(home) / ".tmux/plugins/tmux-agent-monitor/bin/agent-monitor"
            monitor.parent.mkdir(parents=True)
            monitor.touch()
            with (
                patch.dict(os.environ, {"HOME": home, "TMUX": "test", "TMUX_AGENT_DESK_AUTO": "1"}),
                patch("socket.gethostname", return_value=host),
                patch("shutil.which", return_value="/bin/wezterm"),
                patch("time.sleep"),
                patch("subprocess.run", side_effect=run),
            ):
                runpy.run_path(str(SCRIPT), run_name="__main__")
        return commands

    def test_local_requires_gui_and_exact_tty(self) -> None:
        gui = "/Applications/WezTerm.app/Contents/MacOS/wezterm-gui"
        self.assertEqual(len(self.enroll(gui, host="mac")), 2)
        self.assertFalse(self.enroll(gui, host="mac", tty="/dev/pts/11"))
        self.assertFalse(self.enroll("other", host="mac"))
        self.assertFalse(self.enroll(gui, replacement=True))

    def test_direct_ssh_requires_trusted_host_and_terminal_reply(self) -> None:
        expected = [["wezterm", "detail", "--client", "/dev/pts/1"],
                    ["alerts", "on", "--confirm-hooks", "--client", "/dev/pts/1"]]
        self.assertEqual(self.enroll("sshd"), expected)
        self.assertEqual(self.enroll("sshd", offline_gui=True), expected)
        self.assertEqual(self.enroll("sshd-session", term="delayed"), expected)
        self.assertFalse(self.enroll("sshd", host="other"))
        self.assertFalse(self.enroll("sshd", term="0"))
        self.assertFalse(self.enroll("sshd", term="unknown"))
        self.assertFalse(self.enroll("mosh-server"))
        self.assertFalse(self.enroll("sshd", replacement=True))
