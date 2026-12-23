"""Synthetic active tasks run through the actual SessionStart hooks."""
from datetime import timedelta
import unittest
import test_todo_deadlines as harness


class WaitingTests(unittest.TestCase):
    setUp = harness.TodoDeadlineTests.setUp
    contexts = harness.TodoDeadlineTests.contexts
    # Reuse the disposable vault and cross-platform entrypoint harness.
    def test_stale_reply_visibility(self):
        active = self.todos.with_name("in-progress")
        active.mkdir()
        old = self.today - timedelta(days=4)
        edge = self.today - timedelta(days=3)
        wait = f"- 회신 대기({old}): DO_NOT_PRINT"
        text = f"""---
status: in-progress
---
## 미완료
{wait}
- [ ] 회신 대기({old}): DO_NOT_PRINT
- 회신 대기({edge}): DO_NOT_PRINT
- [x] 회신 대기({old}): DO_NOT_PRINT
- 회신 대기(2023-02-29): DO_NOT_PRINT
- 회신 대기: DO_NOT_PRINT
```md
{wait}
```
## 작업 내용
{wait}
"""
        (active / "a.md").write_bytes(b"\xef\xbb\xbf" + text.replace("\n", "\r\n").encode())
        (active / "b.md").write_text(text.replace("in-progress", "done"), encoding="utf-8")
        (active / "c.md").write_text(text.replace("status: ", "status: done\nstatus: "), encoding="utf-8")
        (active / "link.md").symlink_to(active / "a.md")
        for cmd, context in self.contexts():
            self.assertEqual(context.count("3일 넘게 회신 대기 중인 항목 2개"), 1, cmd)
        (active / "a.md").unlink()
        for cmd, context in self.contexts():
            self.assertNotIn("## 오래된 회신 대기", context, cmd)
