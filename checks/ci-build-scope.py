"""Conservative build selection for the existing Nix CI flake job."""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path


def git(root: Path, *args: str) -> bytes:
    return subprocess.check_output(
        ["git", "-C", str(root), *args], stderr=subprocess.DEVNULL
    )


def documentation_diff(raw: bytes) -> bool:
    # --raw -z --no-renames gives header/path pairs, including both ends
    # of a rename as separate deletion/addition records.
    fields = raw.split(b"\0")
    if len(fields) < 3 or fields[-1] != b"" or len(fields) % 2 != 1:
        return False
    for header, path in zip(fields[:-1:2], fields[1:-1:2]):
        match = re.fullmatch(
            rb":(000000|100644) (000000|100644) [0-9a-f]+ [0-9a-f]+ ([ADM])",
            header,
        )
        if not match:
            return False
        old, new, status = match.groups()
        if (old, new) != {
            b"A": (b"000000", b"100644"),
            b"D": (b"100644", b"000000"),
            b"M": (b"100644", b"100644"),
        }[status]:
            return False
        # Only ordinary Markdown documentation. Root policy files and
        # all executable, symlink, generated and unknown paths stay full.
        if path != b"README.md" and not re.fullmatch(
            rb"docs/(?:[A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+\.md", path
        ):
            return False
    return True


def merge_revisions(root: Path, event_name: str, event_path: Path) -> tuple[str, str] | None:
    if event_name != "pull_request":
        return None
    try:
        event = json.loads(event_path.read_text(encoding="utf-8"))
        pr = event["pull_request"]
        base, head = pr["base"]["sha"], pr["head"]["sha"]
        if not all(
            isinstance(sha, str) and re.fullmatch(r"[0-9a-f]{40}", sha)
            for sha in (base, head)
        ):
            return None
        # Actions checks out the PR test-merge commit. Do not classify a
        # different revision, a stale base, or an unexpected checkout.
        parents = git(root, "rev-list", "--parents", "-n", "1", "HEAD").split()
        if len(parents) != 3 or parents[1:] != [base.encode(), head.encode()]:
            return None
        return base, parents[0].decode("ascii")
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        return None


def build_mode(root: Path, event_name: str, event_path: Path) -> str:
    revisions = merge_revisions(root, event_name, event_path)
    if revisions is None:
        return "full"
    base, candidate = revisions
    try:
        raw = git(
            root, "diff", "--raw", "-z", "--no-renames", "--no-ext-diff",
            "--no-abbrev", "--ignore-submodules=none", base, candidate, "--",
        )
        return "docs-only" if documentation_diff(raw) else "full"
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        return "full"


# Observation only: this list mirrors the five explicit workflow build targets.
# It must not control their execution or grant permission to reuse build evidence.
TARGETS = {
    "unreal": 'f.homeConfigurations."ryjen@unreal-verify".activationPackage',
    "openwork": 'f.packages.x86_64-linux.openwork',
    "home-manager": 'f.homeConfigurations."ryjen@verify".activationPackage',
    "dubnium": 'f.homeConfigurations."ryjen@dubnium".activationPackage',
    "nixos": 'f.nixosConfigurations.verify.config.system.build.toplevel',
}
DRV = re.compile(r"/nix/store/[0-9abcdfghijklmnpqrsvwxyz]{32}-[^/\s]+\.drv")


def evaluate_targets(root: Path, revision: str) -> dict[str, str] | None:
    if not re.fullmatch(r"[0-9a-f]{40}", revision):
        return None
    # Use an exact Git revision, not a path export that loses flake metadata.
    # Match the shallow Git checkout used by CI, without fetching history.
    ref = "git+" + root.resolve().as_uri() + "?rev=" + revision + "&shallow=1"
    fields = " ".join(
        f'{json.dumps(name)} = ({expression}).drvPath;'
        for name, expression in TARGETS.items()
    )
    expr = (
        f"let f = builtins.getFlake {json.dumps(ref)}; in "
        f"{{ revision = f.rev; targets = {{ {fields} }}; }}"
    )
    try:
        raw = subprocess.check_output(
            ["nix", "eval", "--json", "--no-write-lock-file", "--no-update-lock-file",
             "--option", "accept-flake-config", "false", "--option",
             "allow-import-from-derivation", "false", "--expr", expr],
            cwd=root, stderr=subprocess.PIPE, timeout=120,
        )
        result = json.loads(raw)
        targets = result["targets"]
        if result["revision"] != revision or not isinstance(targets, dict):
            return None
        if targets.keys() != TARGETS.keys() or not all(
            isinstance(path, str) and DRV.fullmatch(path) for path in targets.values()
        ):
            return None
        return targets
    except subprocess.CalledProcessError as exc:
        # Report fixed categories only; raw evaluator output is untrusted.
        stderr = (exc.stderr or b"").lower()
        category = "nix-evaluation-failed"
        for marker, reason in (
            (b"shallow", "shallow-repository"),
            (b"unrecognised flag", "unsupported-flag"),
            (b"unrecognized flag", "unsupported-flag"),
            (b"import-from-derivation", "import-from-derivation"),
            (b"lock file", "lockfile"),
        ):
            if marker in stderr:
                category = reason
                break
        print(f"Derivation observation: {category} (exit {exc.returncode})", file=sys.stderr)
        return None
    except subprocess.TimeoutExpired:
        print("Derivation observation: evaluation-timeout", file=sys.stderr)
        return None
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        print("Derivation observation: unavailable or invalid output", file=sys.stderr)
        return None


def observe(root: Path, event_name: str, event_path: Path) -> dict:
    revisions = merge_revisions(root, event_name, event_path)
    report = {"mode": "observation-only", "status": "unknown"}
    if revisions is None:
        return report
    base, candidate = revisions
    report.update(base=base, candidate=candidate)
    previous = evaluate_targets(root, base)
    current = evaluate_targets(root, candidate) if previous is not None else None
    if previous is None or current is None:
        report["failed_revision"] = "base" if previous is None else "candidate"
        return report
    report["status"] = "compared"
    report["targets"] = {
        name: {
            "base_drv": previous[name],
            "candidate_drv": current[name],
            "identity": "unchanged" if previous[name] == current[name] else "changed",
        }
        for name in TARGETS
    }
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--observe", action="store_true", help="report identities; never skip builds")
    if parser.parse_args().observe:
        print(json.dumps(observe(
            Path.cwd(), os.environ.get("GITHUB_EVENT_NAME", ""),
            Path(os.environ.get("GITHUB_EVENT_PATH", "")),
        ), sort_keys=True))
        return
    mode = build_mode(
        Path.cwd(),
        os.environ.get("GITHUB_EVENT_NAME", ""),
        Path(os.environ.get("GITHUB_EVENT_PATH", "")),
    )
    print(f"Explicit integration build scope: {mode}")
    with Path(os.environ["GITHUB_OUTPUT"]).open("a", encoding="utf-8") as output:
        output.write(f"mode={mode}\n")


if __name__ == "__main__":
    main()
