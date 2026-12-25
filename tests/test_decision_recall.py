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

    def test_same_topic_new_work_exclusion_is_in_description(self):
        description = re.search(r"^description: (.+)$", SKILL.read_text("utf-8"), re.M).group(1)
        self.assertIn("주제당 1회", description)
        self.assertIn("이미 검색한 주제의 연속 작업은 제외", description)

    def test_recall_search_can_look_beyond_new_task_grep_budget(self):
        principles = SKILL.read_text("utf-8").split("## 원칙", 1)[1]
        self.assertIn("새 작업 전 검색은 grep 1~2회", principles)
        self.assertIn("결정 조회는 같은 주제의 변경·중단 기록을 확인하는 데 필요한 만큼 추가로 검색", principles)

    def test_missing_details_are_reported_only_when_requested(self):
        skill = SKILL.read_text("utf-8")
        lookup = skill.split("## 결정 조회", 1)[1].split("## 원칙", 1)[0]
        self.assertIn("그 부분은 생략하되, 사용자가 해당 날짜나 이유를 물었을 때만", lookup)

    def test_missing_vault_has_an_explicit_recall_exception(self):
        skill = SKILL.read_text("utf-8")
        step = re.search(r"^8\. (.+)$", skill, re.M).group(1)
        self.assertIn("vault 자체가 없으면", step)
        self.assertIn("과거 결정 질문에는 기록을 확인할 수 없다고 답한다", step)

    def test_both_readmes_describe_both_roles(self):
        for variant in ("app", "cli"):
            with self.subTest(variant=variant):
                readme = (ROOT / f"readmes/README-{variant}.md").read_text("utf-8")
                self.assertIn("| `kb-lookup` | 새 작업 전 검색, 지난 결정 질문에 답하기 |", readme)
