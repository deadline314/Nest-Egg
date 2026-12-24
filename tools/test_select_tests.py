"""受影響測試挑選工具（tools/select_tests.py）與 tools/run_tests_changed.sh 的測試（NE-263）。

在暫存資料夾建一個小 git repo，不動專案本身：
  - 檔名含中文、系統編碼是 cp950（繁中 Windows）時仍能正確挑選
  - git 指令失敗、基準不存在、工具當掉時以失敗結束，不會當成「沒有受影響的測試」
  - 只改文件或票時仍回報沒有受影響的測試並以成功結束
用法：python tools/test_select_tests.py（殼層腳本的測試需要 bash 與 git；沒有時略過）
"""
import contextlib
import io
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import select_tests as st  # noqa: E402


def remove_tree(path):
    """刪掉測試用的暫存專案。Windows 上 git 的物件檔是唯讀的，剛建立的檔案也可能被系統掃描短暫鎖住：
    先改成可寫再刪，被鎖住時短暫重試（最多約 5 秒），不留下暫存資料夾也不讓測試因清理失敗。"""
    import stat
    import time

    def make_writable(func, target, _info):
        os.chmod(target, stat.S_IWRITE)
        func(target)

    for _ in range(20):
        try:
            shutil.rmtree(path, onexc=make_writable)
            return
        except FileNotFoundError:
            return
        except PermissionError:
            time.sleep(0.25)
    shutil.rmtree(path, ignore_errors=True)


def temp_root(case):
    root = Path(tempfile.mkdtemp())
    case.addCleanup(remove_tree, root)
    return root

TOOLS = Path(__file__).resolve().parent
HAVE_GIT = shutil.which("git") is not None
HAVE_BASH = shutil.which("bash") is not None
CHINESE_CODE = "game/道具/中文道具.gd"
CHINESE_TICKET = "pm/Nest-Egg/[NE-1]中文票.md"


def git(repo, *args):
    subprocess.run(["git", *args], cwd=repo, check=True, capture_output=True)


def write(repo, rel, text):
    path = Path(repo) / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")


def make_repo(root):
    """一個最小的專案：一個中文檔名的遊戲程式、一個用到它的測試套件、一張中文檔名的票。回傳基準 commit。"""
    git(root, "init", "-q")
    for key, value in (("user.name", "Test"), ("user.email", "test@example.com"), ("core.quotepath", "false"), ("core.autocrlf", "false")):
        git(root, "config", key, value)
    write(root, "project.godot", "[application]\n")
    write(root, CHINESE_CODE, "extends Node\nvar power := 1\n")
    write(root, "tests/suite/prop_suite.gd", 'class_name PropSuite\nextends Node\nconst PROP := preload("res://game/道具/中文道具.gd")\n')
    write(root, "tests/suite/other_suite.gd", "class_name OtherSuite\nextends Node\n")
    write(root, CHINESE_TICKET, "# 票\n")
    git(root, "add", "-A")
    git(root, "commit", "-q", "-m", "init")
    return subprocess.run(["git", "rev-parse", "HEAD"], cwd=root, check=True, capture_output=True, text=True).stdout.strip()


# 在子程序裡模擬繁中 Windows：關掉 UTF-8 模式、系統編碼回報 cp950，再照常執行挑選工具。
CP950_PRELUDE = (
    "import locale, runpy, sys\n"
    "locale.getencoding = locale.getpreferredencoding = lambda *a: 'cp950'\n"
    "sys.argv = sys.argv[1:]\n"
    "runpy.run_path(sys.argv[0], run_name='__main__')\n"
)


def run_cli_cp950(root, *argv):
    """以 cp950 為系統編碼執行 root 底下那份 select_tests.py，回傳（結束代碼, stdout, stderr）。"""
    env = {k: v for k, v in os.environ.items() if k not in ("PYTHONUTF8", "PYTHONIOENCODING")}
    result = subprocess.run([sys.executable, "-X", "utf8=0", "-c", CP950_PRELUDE, str(Path(root) / "tools" / "select_tests.py"), *argv], cwd=root, capture_output=True, env=env)
    return result.returncode, result.stdout.decode("utf-8").strip(), result.stderr.decode("utf-8")


def copy_tools(root):
    (Path(root) / "tools").mkdir(exist_ok=True)
    for name in ("run_tests_changed.sh", "select_tests.py"):
        shutil.copy(TOOLS / name, Path(root) / "tools" / name)


def run_main(*argv):
    """在目前的 ROOT 上執行 select_tests.main()，回傳（結束代碼, stdout, stderr）。"""
    out, err = io.StringIO(), io.StringIO()
    with mock.patch.object(sys, "argv", ["select_tests.py", *argv]), contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        code = st.main()
    return code, out.getvalue().strip(), err.getvalue()


@unittest.skipUnless(HAVE_GIT, "需要 git")
class SelectTestsTest(unittest.TestCase):
    def setUp(self):
        self.root = temp_root(self)
        copy_tools(self.root)
        self.base = make_repo(self.root)
        patch = mock.patch.object(st, "ROOT", self.root)
        patch.start()
        self.addCleanup(patch.stop)

    def test_chinese_paths_are_listed(self):
        files = st.tracked_files()
        self.assertIn(CHINESE_CODE, files)
        self.assertNotIn(CHINESE_TICKET, files, "pm/ 仍要排除")
        write(self.root, CHINESE_TICKET, "# 改過的票\n")
        self.assertIn(CHINESE_TICKET, st.changed_files(self.base))

    def test_changed_chinese_code_selects_its_suite_under_cp950(self):
        write(self.root, CHINESE_CODE, "extends Node\nvar power := 2\n")
        self.assertEqual(run_cli_cp950(self.root, "--base", self.base), (0, "PropSuite", ""))

    def test_paths_survive_default_quotepath(self):
        """core.quotePath 預設開啟時 git 會把中文檔名加上引號與跳脫；挑選結果不能因此改變。"""
        git(self.root, "config", "core.quotepath", "true")
        write(self.root, CHINESE_CODE, "extends Node\nvar power := 3\n")
        self.assertEqual(run_main("--base", self.base)[:2], (0, "PropSuite"))

    def test_only_ticket_changed_selects_nothing_under_cp950(self):
        write(self.root, CHINESE_TICKET, "# 改過的票\n")
        self.assertEqual(run_cli_cp950(self.root, "--base", self.base), (0, "", ""))

    def test_missing_base_fails_with_reason(self):
        code, out, err = run_main("--base", "不存在的基準")
        self.assertEqual(code, 2)
        self.assertEqual(out, "")
        self.assertIn("不存在的基準", err)

    def test_not_a_git_repo_fails_with_reason(self):
        with tempfile.TemporaryDirectory() as empty, mock.patch.object(st, "ROOT", Path(empty)):
            code, out, err = run_main("--base", "HEAD")
        self.assertEqual((code, out), (2, ""))
        self.assertIn("git 指令失敗", err)

    def test_git_not_installed_fails_with_reason(self):
        with mock.patch.object(st.subprocess, "run", side_effect=FileNotFoundError("git")):
            code, out, err = run_main("--base", self.base)
        self.assertEqual((code, out), (2, ""))
        self.assertIn("無法執行 git", err)

    def test_ignored_snapshots_do_not_hide_an_indirect_suite(self):
        write(self.root, "game/leaf.gd", "class_name Leaf\nextends RefCounted\n")
        write(self.root, "game/host.gd", "class_name Host\nextends RefCounted\nvar leaf: Leaf\n")
        write(self.root, "tests/suite/host.gd", "class_name HostSuite\nextends Node\nvar host: Host\n")
        self.assertEqual(run_main("--files", "game/leaf.gd")[:2], (0, "HostSuite"))
        write(self.root, "diagnostics/.gdignore", "")
        for index in range(31):
            write(self.root, f"diagnostics/nested/source_{index}.gd", f"class_name Snapshot{index}\nextends Node\nvar host: Host\n")
        self.assertEqual(run_main("--files", "game/leaf.gd")[:2], (0, "HostSuite"))

    def test_ignored_duplicate_class_does_not_replace_formal_class(self):
        write(self.root, "game/leaf.gd", "class_name Leaf\nextends RefCounted\n")
        write(self.root, "game/host.gd", "class_name Host\nextends RefCounted\nvar leaf: Leaf\n")
        write(self.root, "tests/suite/host.gd", "class_name HostSuite\nextends Node\nvar host: Host\n")
        write(self.root, "z_archive/.gdignore", "")
        write(self.root, "z_archive/source/copy.gd", "class_name Host\nextends RefCounted\n")
        self.assertEqual(run_main("--files", "game/leaf.gd")[:2], (0, "HostSuite"))

    def test_visible_duplicate_class_fails_with_both_paths(self):
        for path in ["game/first.gd", "game/second.gd"]:
            write(self.root, path, "class_name Duplicate\nextends RefCounted\n")
        code, out, err = run_main("--files", "game/first.gd")
        self.assertEqual((code, out), (2, ""))
        for name in ["Duplicate", "game/first.gd", "game/second.gd"]:
            self.assertIn(name, err)

    def test_new_visible_code_still_selects_its_suite(self):
        write(self.root, "game/new.gd", "class_name NewThing\nextends RefCounted\n")
        write(self.root, "tests/suite/new.gd", "class_name NewSuite\nextends Node\nvar target: NewThing\n")
        self.assertEqual(run_main("--files", "game/new.gd")[:2], (0, "NewSuite"))

    def test_runtime_inputs_select_audit_suite_with_a_reason(self):
        audit = "core/player_text_audit.gd"
        suite = "tests/suite/story_lint.gd"
        write(self.root, audit,
              "class_name PlayerTextAudit\nextends RefCounted\n"
              "# changed-test-inputs: ui/*.gd data/*.json\n"
              "# changed-test-inputs: autoload/*.gd\n")
        write(self.root, suite, "class_name StoryLintSuite\nextends Node\nvar audit: PlayerTextAudit\n")
        workbench_labels = "ui/inventory/inventory_labels.gd"
        write(self.root, workbench_labels, 'extends RefCounted\nconst LABEL := "Workstation"\n')

        code, out, _ = run_main("--files", workbench_labels, "--explain")
        self.assertEqual(code, 0)
        self.assertEqual(out, f"StoryLintSuite: {suite} ← {audit} ← {workbench_labels}")
        self.assertEqual(run_main("--files", "data/story/removed.json")[:2], (0, "StoryLintSuite"))
        self.assertEqual(run_main("--files", "autoload/input_bindings.gd")[:2], (0, "StoryLintSuite"))
        self.assertEqual(run_main("--files", "ui/inventory/copy.png", "docs/review.md")[:2], (0, ""))
        self.assertEqual(run_main("--files", CHINESE_CODE)[:2], (0, "PropSuite"))

    def test_adding_visible_ignore_boundary_runs_all(self):
        write(self.root, "game/.gdignore", "")
        self.assertEqual(run_main("--base", self.base)[:2], (0, "ALL"))

    def test_removing_visible_ignore_boundary_runs_all(self):
        write(self.root, "game/archive/.gdignore", "")
        write(self.root, "game/archive/archived.gd", "extends Node\n")
        git(self.root, "add", "-A")
        git(self.root, "commit", "-q", "-m", "archive fixture")
        base = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=self.root).decode().strip()
        (self.root / "game/archive/.gdignore").unlink()
        self.assertEqual(run_main("--base", base)[:2], (0, "ALL"))


@unittest.skipUnless(HAVE_GIT and HAVE_BASH, "需要 git 與 bash")
class SelectionPrecisionTest(unittest.TestCase):
    """NE-431：挑得準——改腳本要挑到它的資料實例的使用者，改資料不沿著程式之間的引用擴散。"""

    def setUp(self):
        self.root = temp_root(self)
        copy_tools(self.root)
        make_repo(self.root)
        patch = mock.patch.object(st, "ROOT", self.root)
        patch.start()
        self.addCleanup(patch.stop)

    def selected(self, *files):
        code, out, _ = run_main("--files", *files)
        self.assertEqual(code, 0)
        return set(filter(None, out.split(",")))

    def test_script_change_reaches_users_of_its_widely_used_data_instance(self):
        write(self.root, "game/foe.gd", "class_name Foe\nextends Node\n")
        write(self.root, "data/foe.tres", '[gd_resource type="Resource" format=3]\n[ext_resource type="Script" path="res://game/foe.gd" id="1"]\n')
        for index in range(32):
            write(self.root, f"data/levels/l{index}.tres", '[ext_resource type="Resource" path="res://data/foe.tres" id="1"]\n')
        write(self.root, "tests/suite/foe_suite.gd", 'class_name FoeSuite\nextends Node\nconst FOE := "res://data/foe.tres"\n')
        self.assertIn("FoeSuite", self.selected("game/foe.gd"), "the instance shares the script's change, past the hub limit")

    def test_data_change_does_not_spread_through_code_that_names_its_path(self):
        write(self.root, "data/levels/room.tres", "[gd_resource]\n")
        write(self.root, "game/router.gd", 'class_name Router\nextends Node\nconst ROOM := "res://data/levels/room.tres"\n')
        write(self.root, "game/front.gd", "class_name Front\nextends Node\nvar router: Router\n")
        write(self.root, "tests/suite/router_suite.gd", "class_name RouterSuite\nextends Node\nvar router: Router\n")
        write(self.root, "tests/suite/front_suite.gd", "class_name FrontSuite\nextends Node\nvar front: Front\n")
        picked = self.selected("data/levels/room.tres")
        self.assertIn("RouterSuite", picked, "tests of the code that loads the data still run")
        self.assertNotIn("FrontSuite", picked, "code that merely uses that code is not affected by a data edit")
        self.assertIn("FrontSuite", self.selected("game/router.gd"), "a code edit still spreads through code")

    def test_indirectly_reached_suite_does_not_pull_in_suites_using_its_helpers(self):
        write(self.root, "data/thing.tres", "[gd_resource]\n")
        write(self.root, "tests/suite/base_suite.gd", 'class_name BaseSuite\nextends Node\nconst THING := "res://data/thing.tres"\n')
        write(self.root, "tests/suite/borrow_suite.gd", "class_name BorrowSuite\nextends Node\nvar helper: BaseSuite\n")
        picked = self.selected("data/thing.tres")
        self.assertIn("BaseSuite", picked)
        self.assertNotIn("BorrowSuite", picked)
        self.assertIn("BorrowSuite", self.selected("tests/suite/base_suite.gd"), "editing the shared suite itself still reaches its borrowers")

    def test_generated_picture_listing_does_not_pull_in_the_whole_game(self):
        listing = "data/navigation/level_texture_index.json"
        write(self.root, "art/arm.png", "x")
        write(self.root, listing, '{"room": ["res://art/arm.png"]}')
        write(self.root, "tests/suite/list_suite.gd", f'class_name ListSuite\nextends Node\nconst LIST := "res://{listing}"\n')
        self.assertNotIn("ListSuite", self.selected("art/arm.png"), "the listing only says which pictures to load early")
        self.assertIn("ListSuite", self.selected(listing), "the listing itself still counts")

    def test_untracked_import_leftovers_are_not_changes(self):
        write(self.root, "game/stray.gd.uid", "uid://x\n")
        write(self.root, "art/stray.png.import", "[remap]\n")
        write(self.root, "game/fresh.gd", "extends Node\n")
        with mock.patch.object(st, "ROOT", self.root):
            found = st.changed_files("HEAD")
        self.assertIn("game/fresh.gd", found)
        self.assertFalse([name for name in found if "stray" in name], found)

    def test_level_portal_targets_do_not_chain(self):
        write(self.root, "data/levels/a.tres", '[ext_resource type="Resource" path="res://data/levels/b.tres" id="1"]\n')
        write(self.root, "data/levels/b.tres", "[gd_resource]\n")
        write(self.root, "tests/suite/a_suite.gd", 'class_name ASuite\nextends Node\nconst A := "res://data/levels/a.tres"\n')
        self.assertNotIn("ASuite", self.selected("data/levels/b.tres"), "a portal target is not part of the level that points to it")


class RunTestsChangedTest(unittest.TestCase):
    """用假的 run_tests_parallel.sh 記錄被要求跑哪些套件，只驗證挑選與結束代碼。"""

    def setUp(self):
        self.root = temp_root(self)
        copy_tools(self.root)
        write(self.root, "tools/run_tests_parallel.sh", '#!/usr/bin/env bash\necho "RUN $*"\n')
        (self.root / "tools" / "run_tests_parallel.sh").chmod(0o755)
        self.base = make_repo(self.root)

    def run_script(self, *args):
        env = {k: v for k, v in os.environ.items() if k not in ("PYTHONUTF8", "PYTHONIOENCODING")}
        result = subprocess.run(["bash", "tools/run_tests_changed.sh", *args], cwd=self.root, capture_output=True, env=env)
        return SimpleNamespace(code=result.returncode, out=result.stdout.decode("utf-8"), err=result.stderr.decode("utf-8"))

    def test_code_change_runs_selected_suite(self):
        write(self.root, CHINESE_CODE, "extends Node\nvar power := 2\n")
        result = self.run_script(self.base)
        self.assertEqual(result.code, 0, result.err)
        self.assertIn("RUN --only=PropSuite", result.out)

    def test_engine_recipe_and_any_pinned_patch_run_all_suites(self):
        for path in ["tools/godot_audio/build.py", "tools/godot_audio/manifest.json",
                     "tools/godot_audio/dummy-texture-threads.patch", "tools/godot_audio/future-repair.patch"]:
            with self.subTest(path=path):
                write(self.root, path, "engine repair fixture\n")
                try:
                    result = self.run_script(self.base)
                    self.assertEqual(result.code, 0, result.err)
                    self.assertIn("RUN ", result.out)
                    self.assertNotIn("RUN --only=", result.out)
                    self.assertNotIn("沒有受影響的測試要跑", result.out)
                finally:
                    (self.root / path).unlink()

    def test_ticket_only_change_reports_nothing_to_run(self):
        write(self.root, CHINESE_TICKET, "# 改過的票\n")
        result = self.run_script(self.base)
        self.assertEqual(result.code, 0, result.err)
        self.assertIn("沒有受影響的測試要跑", result.out)
        self.assertNotIn("RUN", result.out)

    def test_missing_base_fails(self):
        result = self.run_script("不存在的基準")
        self.assertNotEqual(result.code, 0)
        self.assertNotIn("沒有受影響的測試要跑", result.out)
        self.assertIn("不存在的基準", result.err)

    def test_selector_crash_fails(self):
        write(self.root, "tools/select_tests.py", 'raise RuntimeError("模擬挑選工具當掉")\n')
        result = self.run_script(self.base)
        self.assertNotEqual(result.code, 0)
        self.assertNotIn("沒有受影響的測試要跑", result.out)
        self.assertNotIn("RUN", result.out)
        self.assertIn("模擬挑選工具當掉", result.err)

    def test_cp950_crash_reason_reaches_utf8_shell_log(self):
        # Emulate Windows pipe defaults, while honoring Python's IO contract.
        # No environment variable is supplied by the caller.
        write(self.root, "tools/select_tests.py", 'import os, sys\nsys.stderr.reconfigure(encoding=os.environ.get("PYTHONIOENCODING", "cp950"))\nraise RuntimeError("模擬挑選工具當掉")\n')
        result = self.run_script(self.base)
        self.assertEqual(result.code, 2)
        self.assertNotIn("RUN", result.out)
        self.assertNotIn("沒有受影響的測試要跑", result.out)
        self.assertIn("模擬挑選工具當掉", result.err)
        self.assertIn("沒有跑任何測試", result.err)


class OcclusionAffectedTest(unittest.TestCase):
    """遮擋檢查自己挑過場與關卡（tools/run_occlusion.py，NE-552）：用真的專案資料，不跑 Godot。"""

    def pick(self, path):
        import run_occlusion
        return run_occlusion.affected([path], "HEAD")

    def test_picks_scenes_levels_and_controls(self):
        for path in ("data/cutscene/stages/ch4_pawnshop_kitchen.json", "art/environment/scene_props/pawnshop_kitchen_contacts/table.png",
                     "data/environment/scene_props/pawnshop_kitchen/pawnshop_kitchen__hanging_pans.tres"):
            self.assertTrue(self.pick(path)[0], path)
        self.assertEqual(self.pick("data/levels/ch1_street.tres"), (set(), {"ch1_street"}, False))
        self.assertTrue(self.pick("data/staging/occlusion_rules.json")[2])
        self.assertEqual(self.pick("data/environment/weather.json"), (set(), set(), False))

    def test_short_turns_on_the_graphics_card(self):
        import run_occlusion
        names = {f"s{i:03d}" for i in range(104)}
        parts = run_occlusion.batches("cutscene", names)
        self.assertEqual({n for part in parts for n in part}, names)
        self.assertTrue(all(len(part) <= 8 for part in parts))
        self.assertEqual(run_occlusion.batches("level", set()), [])

    def test_reactions_do_not_change_what_hides_what(self):
        import run_occlusion
        old = 'size = Vector2(4, 9)\nimpacts = PackedStringArray("metal")\ncategory = &"scene"\n'
        reaction = 'size = Vector2(4, 9)\nimpacts = PackedStringArray("wood")\nscar_regions = {\nRect2(0, 0, 1, 1): &"box"\n}\ncategory = &"scene"\n'
        self.assertEqual(run_occlusion.without_reactions(old), run_occlusion.without_reactions(reaction))
        self.assertNotEqual(run_occlusion.without_reactions(old), run_occlusion.without_reactions(old.replace("9", "8")))


if __name__ == "__main__":
    unittest.main()
