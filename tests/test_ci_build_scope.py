from __future__ import annotations

import importlib.util
import json
import subprocess
import tempfile
import unittest
from pathlib import Path

MODULE_PATH = Path(__file__).resolve().parents[1] / "checks" / "ci-build-scope.py"
SPEC = importlib.util.spec_from_file_location("ci_build_scope", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
scope = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(scope)


class BuildScopeTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.name", "Fixture")
        self.git("config", "user.email", "fixture@example.invalid")
        self.write("README.md")
        self.write("docs/guide.md")
        self.write("flake.nix")
        self.git("add", ".")
        self.git("commit", "-qm", "base")
        self.base = self.git("rev-parse", "HEAD")
        self.git("checkout", "-qb", "topic")
        self.event = self.root / ".git" / "event.json"

    def git(self, *args: str) -> str:
        return subprocess.check_output(
            ["git", "-C", str(self.root), *args], stderr=subprocess.DEVNULL
        ).decode().strip()

    def write(self, path: str, content: str = "fixture\n") -> None:
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content, encoding="utf-8")

    def merge(self) -> None:
        self.git("add", "-A")
        self.git("commit", "-qm", "topic", "--allow-empty")
        head = self.git("rev-parse", "HEAD")
        self.git("checkout", "-q", "main")
        self.git("merge", "--no-ff", "-qm", "test merge", "topic")
        self.event.write_text(json.dumps({
            "pull_request": {"base": {"sha": self.base}, "head": {"sha": head}}
        }), encoding="utf-8")

    def mode(self, event_name: str = "pull_request") -> str:
        return scope.build_mode(self.root, event_name, self.event)

    def test_docs_only(self) -> None:
        self.write("README.md", "changed\n")
        self.write("docs/nested/new.md")
        (self.root / "docs/guide.md").unlink()
        self.merge()
        self.assertEqual("docs-only", self.mode())

    def test_mixed_changes(self) -> None:
        self.write("README.md", "changed\n")
        self.write("flake.nix", "changed\n")
        self.merge()
        self.assertEqual("full", self.mode())

    def test_unknown_path(self) -> None:
        self.write("docs/script.sh")
        self.merge()
        self.assertEqual("full", self.mode())

    def test_rename_from_functional_path(self) -> None:
        self.git("mv", "flake.nix", "docs/moved.md")
        self.merge()
        self.assertEqual("full", self.mode())

    def test_rename_to_functional_path(self) -> None:
        self.git("mv", "docs/guide.md", "module.nix")
        self.merge()
        self.assertEqual("full", self.mode())

    def test_symlink(self) -> None:
        (self.root / "docs/link.md").symlink_to("../flake.nix")
        self.merge()
        self.assertEqual("full", self.mode())

    def test_executable_mode(self) -> None:
        (self.root / "docs/guide.md").chmod(0o755)
        self.merge()
        self.assertEqual("full", self.mode())

    def test_no_changes(self) -> None:
        self.merge()
        self.assertEqual("full", self.mode())

    def test_non_pr_events(self) -> None:
        self.write("README.md", "changed\n")
        self.merge()
        for event in ("push", "workflow_dispatch", "merge_group", ""):
            self.assertEqual("full", self.mode(event))

    def test_missing_or_malformed_event(self) -> None:
        self.assertEqual("full", self.mode())
        self.event.write_text("not json", encoding="utf-8")
        self.assertEqual("full", self.mode())

    def test_wrong_checkout_or_base(self) -> None:
        self.write("README.md", "changed\n")
        self.merge()
        self.git("checkout", "-q", "topic")
        self.assertEqual("full", self.mode())
        self.git("checkout", "-q", "main")
        event = json.loads(self.event.read_text())
        event["pull_request"]["base"]["sha"] = "0" * 40
        self.event.write_text(json.dumps(event))
        self.assertEqual("full", self.mode())

    def test_git_error(self) -> None:
        self.write("README.md", "changed\n")
        self.merge()
        with tempfile.TemporaryDirectory() as other:
            self.assertEqual("full", scope.build_mode(
                Path(other), "pull_request", self.event
            ))

    def test_malformed_diff(self) -> None:
        for raw in (b"", b"unexpected\0docs/a.md\0", b":100644 100644 a b M\0"):
            self.assertFalse(scope.documentation_diff(raw))


if __name__ == "__main__":
    unittest.main()
