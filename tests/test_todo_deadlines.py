"""Exercise the real SessionStart entrypoints with a disposable vault."""
import json
import os
from datetime import date, timedelta
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

HOOKS = Path(__file__).resolve().parents[1] / "hooks"


class TodoDeadlineTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.vault = Path(work.name) / "vault with spaces"
        self.todos = self.vault / "00.memory/tasks/todo"
        self.todos.mkdir(parents=True)
        self.today = date.today()

    def contexts(self):
        commands = [[os.environ.get("AI_SESSION_KIT_TEST_BASH", "/bin/bash"),
                     str(HOOKS / "session-context.sh")]]
        if shutil.which("pwsh"):
            commands.append(["pwsh", "-NoLogo", "-NoProfile", "-NonInteractive",
                             "-File", str(HOOKS / "session-context.ps1"),
                             "-VaultPath", str(self.vault), "-StateDirectory", str(self.vault.parent)])
        for command in commands:
            result = subprocess.run(command, capture_output=True, check=True, text=True,
                                    input="{}", timeout=20, env=dict(
                                        os.environ, KB_VAULT=str(self.vault),
                                        AI_SESSION_KIT_STATE_DIR=str(self.vault.parent),
                                        AI_SESSION_KIT_SKIP_UPDATE_CHECK="1",
                                        AI_SESSION_KIT_SKIP_SUMMARY_NUDGE="1"))
            self.assertNotIn("DO_NOT_PRINT", result.stdout + result.stderr)
            yield command[0], json.loads(result.stdout)["hookSpecificOutput"]["additionalContext"]

    def todo(self, name, fields):
        path = self.todos / f"DO_NOT_PRINT-{name}.md"
        path.write_text(f"---\ntitle: DO_NOT_PRINT\n{fields}\n---\nDO_NOT_PRINT\n", encoding="utf-8")
        return path

    def test_local_window_and_no_title_leaks(self):
        for offset in (-1, 0, 1, 3, 4):
            self.todo(offset, f"status: todo\ndue: {self.today + timedelta(days=offset)}")
        quoted = self.todo("bom", f'status: "todo"\ndue: "{self.today}"')
        quoted.write_bytes(b"\xef\xbb\xbf" + quoted.read_bytes().replace(b"\n", b"\r\n"))
        for hook, context in self.contexts():
            self.assertEqual(context.count("기한 지난 할 일 1개, 3일 안 4개"), 1, (hook, context.split("## 할 일 기한")[-1][:80]))
            self.assertIn("새 대화 첫 응답에만", context)

    def test_missing_invalid_closed_or_body_dates_do_not_trigger(self):
        for status in ("done", "cancelled", "in-progress", "archived"):
            self.todo(status, f"status: {status}\ndue: {self.today}")
        for invalid in ("2025-02-29", "2024-02-30", "0000-01-01", "tomorrow", "DO_NOT_PRINT"):
            self.todo(invalid, f"status: todo\ndue: {invalid}")
        self.todo("duplicate", f"status: todo\ndue: {self.today}\ndue: {self.today}")
        self.todo("legacy", f"status: todo\n---\n## 미완료\ndue: {self.today}")
        (self.todos / "partial.md").write_text(f"---\nstatus: todo\ndue: {self.today}\n")
        other = self.vault / "other.md"
        other.write_text(f"---\nstatus: todo\ndue: {self.today}\n---\n")
        (self.todos / "link.md").symlink_to(other)
        for hook, context in self.contexts():
            self.assertNotIn("기한 지난 할 일", context, hook)
            self.assertIn("진행 중 태스크", context)
