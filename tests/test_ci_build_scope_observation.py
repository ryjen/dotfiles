"""Offline tests for the optional CI derivation comparison diagnostic."""
import importlib.util
import json
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "ci_build_scope", Path(__file__).resolve().parents[1] / "checks/ci-build-scope.py"
)
assert spec and spec.loader
scope = importlib.util.module_from_spec(spec)
spec.loader.exec_module(scope)

BASE, HEAD = "a" * 40, "b" * 40
OLD = {name: f"/nix/store/{'a' * 32}-{name}.drv" for name in scope.TARGETS}
NEW = dict(OLD, dubnium=f"/nix/store/{'b' * 32}-dubnium.drv")


class ObservationTests(unittest.TestCase):
    def test_compare_reports_identity_only(self):
        with patch.object(scope, "merge_revisions", return_value=(BASE, HEAD)), patch.object(
            scope, "evaluate_targets", side_effect=[OLD, NEW]
        ):
            report = scope.observe(Path.cwd(), "pull_request", Path("event.json"))
        self.assertEqual(report["mode"], "observation-only")
        self.assertEqual(report["status"], "compared")
        self.assertEqual(report["targets"]["dubnium"]["identity"], "changed")
        self.assertEqual(report["targets"]["unreal"]["identity"], "unchanged")
        self.assertNotIn("skip", report)

    def test_missing_candidate_is_unknown(self):
        with patch.object(scope, "merge_revisions", return_value=(BASE, HEAD)), patch.object(
            scope, "evaluate_targets", side_effect=[OLD, None]
        ):
            report = scope.observe(Path.cwd(), "pull_request", Path("event.json"))
        self.assertEqual(report["status"], "unknown")
        self.assertNotIn("targets", report)
        self.assertEqual(report["failed_revision"], "candidate")

    def test_non_pr_does_not_evaluate(self):
        with patch.object(scope, "evaluate_targets") as evaluate:
            report = scope.observe(Path.cwd(), "push", Path("event.json"))
        evaluate.assert_not_called()
        self.assertEqual(report["status"], "unknown")

    def test_exact_revision_and_complete_targets(self):
        for revision, targets in [(HEAD, OLD), (BASE, {}), (BASE, dict(OLD, unreal="bad"))]:
            with patch.object(subprocess, "check_output", return_value=json.dumps({
                "revision": revision, "targets": targets
            }).encode()):
                self.assertIsNone(scope.evaluate_targets(Path.cwd(), BASE))
        with patch.object(subprocess, "check_output", return_value=json.dumps({
            "revision": BASE, "targets": OLD
        }).encode()) as command:
            self.assertEqual(scope.evaluate_targets(Path.cwd(), BASE), OLD)
        args = command.call_args.args[0]
        self.assertIn("--no-write-lock-file", args)
        self.assertIn("--no-update-lock-file", args)
        self.assertNotIn("--impure", args)
        self.assertIn("?rev=" + BASE + "&shallow=1", args[-1])
        self.assertEqual(command.call_args.kwargs["stderr"], subprocess.PIPE)

    def test_evaluation_failure_unknown(self):
        with patch.object(subprocess, "check_output", side_effect=subprocess.TimeoutExpired("nix", 120)):
            self.assertIsNone(scope.evaluate_targets(Path.cwd(), BASE))

    def test_failed_evaluation_reports_fixed_category(self):
        error = subprocess.CalledProcessError(1, "nix", stderr=b"shallow repository: arbitrary input")
        with patch.object(subprocess, "check_output", side_effect=error), patch("builtins.print") as output:
            self.assertIsNone(scope.evaluate_targets(Path.cwd(), BASE))
        self.assertIn("shallow-repository", output.call_args.args[0])
        self.assertNotIn("arbitrary input", output.call_args.args[0])


if __name__ == "__main__":
    unittest.main()
