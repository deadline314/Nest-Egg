"""The prop pipeline writes LF on every platform (Windows text mode would write CRLF and show the whole file as changed)."""
import ast
import tempfile
import unittest
from pathlib import Path

import build_props

HERE = Path(__file__).parent


class PropLineEndingsTest(unittest.TestCase):
    def test_new_tres_is_lf(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "prop.tres"
            build_props.write_new_tres(path, "p", {"layer": 1, "casts_shadow": True}, "res://p.png", (10, 20))
            self.assertNotIn(b"\r", path.read_bytes())

    def test_every_text_write_names_lf(self):
        for name in ("qwen_props.py", "build_props.py"):
            tree = ast.parse((HERE / name).read_text(encoding="utf-8"))
            for node in ast.walk(tree):
                if isinstance(node, ast.Call) and getattr(node.func, "attr", "") == "write_text":
                    newline = [k.value.value for k in node.keywords if k.arg == "newline"]
                    self.assertEqual(newline, ["\n"], f"{name}:{node.lineno} write_text without newline='\\n'")


if __name__ == "__main__":
    unittest.main()
