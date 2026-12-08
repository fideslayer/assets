"""Tests for scripts/validate-assets.py."""

import contextlib
import importlib.util
import io
import os
import subprocess
import tempfile
import unittest
from unittest import mock
from pathlib import Path

spec = importlib.util.spec_from_file_location("validate_assets", Path(__file__).with_name("validate-assets.py"))
validate_assets = importlib.util.module_from_spec(spec)
spec.loader.exec_module(validate_assets)

GOOD_SVG = '<svg xmlns="http://www.w3.org/2000/svg"/>'


class ValidateAssetsTest(unittest.TestCase):
    def repo(self, files: dict[str, str]) -> Path:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        subprocess.run(["git", "init", "-q"], cwd=root, check=True)
        for name, text in files.items():
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
        subprocess.run(["git", "add", "-A"], cwd=root, check=True)
        return root

    def test_valid_repo_passes(self):
        root = self.repo({"logos/.gitkeep": "", "logos/a-b.svg": GOOD_SVG, "exports/clip1.mp4": ""})
        self.assertEqual(validate_assets.validate(root), [])

    def test_lfs_pointer_mp4_passes(self):
        pointer = "version https://git-lfs.github.com/spec/v1\noid sha256:" + "0" * 64 + "\nsize 1\n"
        root = self.repo({"exports/videos/clip.mp4": pointer})
        self.assertEqual(validate_assets.validate(root), [])

    def test_missing_roots_and_untracked_files_are_ignored(self):
        root = self.repo({"README.md": ""})
        (root / "logos").mkdir()
        (root / "logos" / "Bad Name.png").write_text("")
        self.assertEqual(validate_assets.validate(root), [])

    def test_bad_names_are_reported_escaped(self):
        root = self.repo({"logos/Bad.svg": GOOD_SVG, "logos/noext": "", "logos/a.b.png": "", "logos/x\ty.png": ""})
        errors = validate_assets.validate(root)
        self.assertEqual(len(errors), 4)
        self.assertTrue(all("\t" not in e for e in errors))
        self.assertTrue(any("'logos/x\\ty.png'" in e for e in errors))

    def test_nested_folder_names_are_checked(self):
        root = self.repo({"logos/Sub/a.svg": GOOD_SVG})
        self.assertEqual(len(validate_assets.validate(root)), 1)

    def test_tracked_file_named_like_a_root_is_reported(self):
        root = self.repo({"logos": ""})
        self.assertEqual(len(validate_assets.validate(root)), 1)

    def test_utf16_svg_is_reported(self):
        root = self.repo({})
        (root / "logos").mkdir()
        (root / "logos" / "a.svg").write_bytes(GOOD_SVG.encode("utf-16"))
        subprocess.run(["git", "add", "-A"], cwd=root, check=True)
        self.assertEqual(len(validate_assets.validate(root)), 1)

    def test_bad_svg_is_reported(self):
        root = self.repo({
            "logos/broken.svg": "<svg",
            "logos/entity.svg": '<!DOCTYPE svg [<!ENTITY a "b">]><svg>&a;</svg>',
        })
        self.assertEqual(len(validate_assets.validate(root)), 2)

    def test_unreadable_svg_is_reported_not_raised(self):
        root = self.repo({"logos/a.svg": GOOD_SVG})
        (root / "logos" / "a.svg").unlink()
        (root / "logos" / "a.svg").mkdir()
        errors = validate_assets.validate(root)
        self.assertEqual(len(errors), 1)

    def test_doctype_text_in_comment_or_cdata_is_allowed(self):
        root = self.repo({
            "logos/comment.svg": "<svg><!-- <!DOCTYPE and <!ENTITY are refused only as declarations --></svg>",
            "logos/cdata.svg": "<svg><style><![CDATA[ <!DOCTYPE x> ]]></style></svg>",
        })
        self.assertEqual(validate_assets.validate(root), [])

    def test_unbound_namespace_prefix_is_reported(self):
        root = self.repo({"logos/a.svg": '<svg xmlns="http://www.w3.org/2000/svg"><use xlink:href="#a"/></svg>'})
        self.assertEqual(len(validate_assets.validate(root)), 1)

    def test_symlink_is_reported(self):
        root = self.repo({"logos/real.svg": GOOD_SVG})
        (root / "logos" / "link.svg").symlink_to("real.svg")
        subprocess.run(["git", "add", "-A"], cwd=root, check=True)
        errors = validate_assets.validate(root)
        self.assertEqual(len(errors), 1)
        self.assertIn("symlink", errors[0])

    def test_oversized_svg_is_reported(self):
        root = self.repo({"logos/big.svg": "<svg>" + " " * validate_assets.MAX_SVG_BYTES + "</svg>"})
        errors = validate_assets.validate(root)
        self.assertEqual(len(errors), 1)
        self.assertIn("larger than", errors[0])

    def test_main_from_a_subfolder_uses_the_repo_root(self):
        root = self.repo({"logos/Bad.svg": GOOD_SVG})
        previous = os.getcwd()
        self.addCleanup(os.chdir, previous)
        os.chdir(root / "logos")
        with contextlib.redirect_stderr(io.StringIO()) as stderr:
            self.assertEqual(validate_assets.main(), 1)
        self.assertIn("Bad.svg", stderr.getvalue())

    def test_git_failure_prints_a_message_not_a_traceback(self):
        with tempfile.TemporaryDirectory() as tmp:
            previous = os.getcwd()
            self.addCleanup(os.chdir, previous)
            os.chdir(tmp)
            # Hide any repository the environment points git at, such as a hook's GIT_DIR.
            env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
            env["GIT_CEILING_DIRECTORIES"] = str(Path(tmp).parent)
            with mock.patch.dict(os.environ, env, clear=True), contextlib.redirect_stderr(io.StringIO()) as stderr:
                self.assertEqual(validate_assets.main(), 1)
        self.assertIn("could not list tracked files", stderr.getvalue())


if __name__ == "__main__":
    unittest.main()
