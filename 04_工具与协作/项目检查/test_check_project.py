"""Exercise project checks without touching the checkout, player data or Git refs."""
from hashlib import sha256
from io import BytesIO, StringIO
import sys
import unittest
from unittest.mock import patch
from zipfile import ZipFile

if __package__:
    from . import check_project as rules
else:
    import check_project as rules


def package(name="Play.exe", content=b"fixture"):
    stream = BytesIO()
    with ZipFile(stream, "w") as archive:
        archive.writestr(name, content)
    return stream.getvalue()


class ProjectRules(unittest.TestCase):
    def setUp(self):
        self.files = {p: "# 正文\n\n**版本 V0.1**".encode() for p in rules.PLANS}
        self.name = "03_Build/试玩.zip"
        self.test = rules.TESTS + "nested/progress.gd"

    def open(self, path):
        if path not in self.files:
            raise FileNotFoundError(path)
        return BytesIO(self.files[path])

    def errors(self, *changed, release=False):
        return rules.check(set(self.files), set(changed), self.open, release)[0]

    def add_zip(self, data):
        self.files[self.name] = data
        self.files[self.name + ".sha256"] = (sha256(data).hexdigest() + "  试玩.zip\r\n").encode()

    def test_modules_version_and_required_pages(self):
        self.assertFalse(self.errors())
        self.files["00_Doc/另存/技能.md"] = self.files["00_Doc/战斗/技能.md"]
        self.files["00_Doc/文案/NPC.md"] = b" "
        del self.files["00_Doc/数值/README.md"]
        self.assertEqual(len(self.errors()), 3)

    def test_doc_versions_can_coexist(self):
        self.files.update({
            "00_Doc/战斗/技能.md": "# 技能\n\n**版本 V0.2**".encode(),
            "00_Doc/战斗/符文.md": "**V0.2 · 第一版评审稿**".encode(),
            "00_Doc/战斗/提案.md": "**基于 V0.1.2 · 设计评审稿**".encode(),
            "00_Doc/大纲/复盘.md": "# 雾径试炼 · v0.2 团队试玩".encode(),
            "00_Doc/大纲/验收.md": "# 五档试玩与 V0.2.7.3 验收".encode(),
            "00_Doc/文案/分镜.md": b"---\nversion: V0.2.11\n---",
            "00_Doc/系统/天赋盘.html": "<title>炼金天赋盘 V0.1</title>".encode(),
        })
        self.assertFalse(self.errors())

    def test_doc_version_requires_a_valid_header(self):
        for text in ("# 设计\n参考 V0.1 大纲", "[V0.1 大纲](README.md)",
                     "**版本 V0.**", "**版本 V0.1beta**", "版本 V0.2.",
                     "\n" * 512 + "**版本 V0.2**"):
            with self.subTest(text=text):
                self.files["00_Doc/战斗/技能.md"] = text.encode()
                errors = self.errors()
                self.assertEqual(len(errors), 1)
                self.assertIn("文首缺少有效版本号", errors[0])

    def test_doc_links_and_migrated_pages(self):
        self.files["00_Doc/战斗/技能.md"] += "\n[物品](../系统/道具.md#分类) [目录](README.md)".encode()
        self.assertFalse(self.errors("00_Doc/系统/1.5系统_持续设计记录.md"))
        self.files["00_Doc/战斗/技能.md"] += b"\n![missing](shot.png)"
        self.assertIn("shot.png", self.errors()[0])

    def test_unique_plan_entries(self):
        self.files["00_Doc/文案/技能.md"] = self.files["00_Doc/战斗/技能.md"]
        self.assertIn("重复", self.errors()[0])

    def test_art_links_follow_the_selected_snapshot(self):
        guide = "00_Doc/关卡/README.md"
        self.files[guide] += b"\n![concept](../../05_Art/ArtSource/scene.png)"
        self.files["ArtSource/scene.png"] = b"old"
        self.assertIn("05_Art/ArtSource/scene.png", self.errors()[0])
        self.files["05_Art/ArtSource/scene.png"] = self.files.pop("ArtSource/scene.png")
        self.assertFalse(self.errors())

    def test_cache_paths(self):
        self.files["02_Prototype/AlchemyGodot/project.godot"] = b"game"
        self.assertFalse(self.errors())
        for path in (".codex_tmp/log", "02_Prototype/AlchemyGodot/.godot/editor/foo",
                     "tools/__pycache__/test.pyc", "02_Prototype/AlchemyHD2D/Saved/test.sav"):
            self.files[path] = b""
        self.assertEqual(len(self.errors()), 4)

    def test_only_changed_tracked_tests(self):
        self.files[self.test] = b'func run():\n\tvar p = "user://progress.cfg"\n'
        self.assertFalse(self.errors(rules.TESTS + "removed.gd"))
        self.assertIn(self.test + ":2", self.errors(self.test)[0])
        errors, _ = rules.check(rules.PLANS, {self.test}, self.open)
        self.assertFalse(errors)

    def test_guard_and_false_guards(self):
        use = '    data.load("user://progress.cfg")'
        guard = '    if not OS.get_cmdline_user_args().has("--migration-test"):\n        return\n'
        self.assertIsNone(rules.unsafe_save_line("func run():\n" + guard + use))
        self.assertIsNone(rules.unsafe_save_line(
            "func run():\n    var args := OS.get_cmdline_user_args()\n"
            "    if '--migration-test' not in args:\n        quit(1)\n        return\n" + use))
        for before in ('    # ' + guard, '    print("--migration-test")\n',
                       guard.replace("not ", ""), guard.replace("return", "pass"),
                       guard + "func other():\n", ""):
            self.assertIsNotNone(rules.unsafe_save_line("func run():\n" + before + use))
        self.assertIsNotNone(rules.unsafe_save_line("func run():\n" + use + "\n" + guard))

    def test_fixture_and_other_real_paths(self):
        for safe in ('var p = "user://progress_test.cfg"', '# load("user://progress.cfg")',
                     "stage.save_path = 'res://.godot/qa/progress.cfg'"):
            self.assertIsNone(rules.unsafe_save_line(safe))
        for unsafe in ("game_settings.cfg", "progress.workshop-demo.cfg"):
            self.assertEqual(rules.unsafe_save_line(f"cfg.load('user://{unsafe}')"), 1)

    def test_constant_and_conditional_scope(self):
        source = ('const LIVE := "user://progress.cfg"\nfunc run():\n'
                  '    if OS.get_cmdline_user_args().has("--migration-test"):\n'
                  '        cfg.load(LIVE)\n')
        self.assertIsNone(rules.unsafe_save_line(source))
        self.assertEqual(rules.unsafe_save_line(source + "    cfg.save(LIVE)"), 5)

    def test_nested_return_does_not_guard_outer_scope(self):
        source = ('func run():\n    if not OS.get_cmdline_user_args().has("--migration-test"):\n'
                  '        if quiet:\n            return\n    cfg.load("user://progress.cfg")')
        self.assertEqual(rules.unsafe_save_line(source), 5)

    def test_missing_file_on_disk(self):
        self.add_zip(package())
        tracked = set(self.files)
        del self.files[self.name]
        errors, _ = rules.check(tracked, set(), self.open, release=True)
        self.assertTrue(errors)

    def test_real_zip_and_mismatched_record(self):
        self.add_zip(package())
        self.assertFalse(self.errors(release=True))
        self.files[self.name + ".sha256"] = b"0" * 64
        self.assertTrue(self.errors())
        self.add_zip(package())
        self.files[self.name + ".sha256"] = self.files[self.name + ".sha256"][:64] + b"  Wrong.zip"
        self.assertTrue(self.errors())

    def test_absent_or_invalid_package(self):
        self.assertTrue(self.errors(release=True))
        self.add_zip(b"not a zip")
        self.assertTrue(self.errors())
        self.add_zip(package("Play.cmd"))
        self.assertTrue(self.errors(release=True))
        del self.files[self.name + ".sha256"]
        self.assertTrue(self.errors())
        self.add_zip(package())
        del self.files[self.name]
        self.assertTrue(self.errors())

    def test_pointer_is_not_a_release(self):
        data = package()
        self.add_zip(data)
        pointer = ("version https://git-lfs.github.com/spec/v1\n"
                   f"oid sha256:{sha256(data).hexdigest()}\nsize {len(data)}\n").encode()
        self.files[self.name] = pointer
        self.assertFalse(self.errors())
        self.assertTrue(self.errors(release=True))
        self.files[self.name] = pointer.replace(b"sha256:", b"sha256:0")
        self.assertTrue(self.errors())
        self.files[self.name] = pointer
        self.files[self.name + ".sha256"] = b"0" * 64
        self.assertTrue(self.errors())

    def test_worktree_dialogue_move_checks_new_test_and_link_target(self):
        old = rules.TESTS + "old_bubble.gd"
        script = "02_Prototype/AlchemyGodot/scripts/ui/story_dialogue.gd"

        def git(argv, cwd):
            if "rev-parse" in argv:
                return b"resolved\n"
            if "diff" in argv:
                return old.encode()
            if "--cached" in argv:
                return old.encode()
            self.assertIn("02_Prototype/AlchemyGodot", argv)
            if "--deleted" in argv:
                return old.encode()
            return (self.test + "\0" + script).encode()

        with patch.object(rules.subprocess, "check_output", side_effect=git), \
                patch.object(sys, "argv", ["check"]), patch.object(sys, "stdout", StringIO()), \
                patch.object(rules, "check", return_value=([], "")) as check:
            self.assertEqual(rules.main(), 0)
            tracked, changed = check.call_args.args[:2]
            self.assertEqual(tracked, {self.test, script})
            self.assertEqual(tracked & changed, {self.test})

    def test_cli_index_and_baseline(self):
        def git(argv, cwd):
            self.assertEqual(cwd, rules.ROOT)
            self.assertEqual(argv[0], "chosen-git")
            if "rev-parse" in argv:
                self.assertIn("base^{commit}", argv)
                return b"resolved\n"
            if "ls-files" in argv:
                return "\0".join(self.files).encode()
            if "diff" in argv:
                self.assertIn("resolved", argv)
                self.assertIn("--cached", argv)
                return b""
            self.assertIn("show", argv)
            return self.files[argv[-1].removeprefix(":")]

        with patch.object(rules.subprocess, "check_output", side_effect=git), \
                patch.object(sys, "argv", ["check", "--git", "chosen-git", "--base", "base", "--staged"]), \
                patch.object(sys, "stdout", StringIO()):
            self.assertEqual(rules.main(), 0)


if __name__ == "__main__":
    unittest.main()
