"""Offline packaging/routing checks; see decision-recall-cases.md for conversation QA."""
import json
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
SKILL = ROOT / "skills/kb-lookup/SKILL.md"


class DecisionRecallContract(unittest.TestCase):
    def test_installable_skill_advertises_both_intents(self):
        manifest = json.loads((ROOT / ".claude-plugin/marketplace.json").read_text("utf-8"))
        plugin = next(p for p in manifest["plugins"] if p["name"] == "ex-brain")
        self.assertIn("./skills/kb-lookup", plugin["skills"])
        files = (ROOT / "tests/expected-artifact-manifest.txt").read_text("utf-8").splitlines()
        self.assertIn(SKILL.relative_to(ROOT).as_posix(), files)
        header, _, _ = SKILL.read_text("utf-8").removeprefix("---\n").partition("\n---\n")
        description = re.search(r"^description: (.+)$", header, re.M).group(1)
        for intent in ("새 작업", "이전에", "왜", "언제", "일반 상식 질문"):
            with self.subTest(intent=intent):
                self.assertIn(intent, description)

    def test_user_example_enters_read_only_lookup_not_general_advice(self):
        skill = SKILL.read_text("utf-8")
        readme = (ROOT / "readmes/README-app.md").read_text("utf-8")
        phrase = "이사 업체 어디로 하기로 했지?"
        self.assertIn(phrase, readme.split("## 일할 때 이렇게 말하면 됩니다", 1)[1].split("## ", 1)[0])
        trigger = skill.split("## 트리거 조건", 1)[1].split("### 제외", 1)[0]
        self.assertIn(phrase, trigger)
        self.assertIn("일반 조언은 해당하지 않는다", trigger)
        lookup = skill.split("## 결정 조회", 1)[1].split("## 원칙", 1)[0]
        for rule in ("tasks/done/", "tasks/cancelled/", "명시적으로 변경", "충돌", "조회만", "기록에 없"):
            with self.subTest(rule=rule):
                self.assertIn(rule, lookup)
