"""Conservative build selection for the existing Nix CI flake job."""
from __future__ import annotations

import json
import os
import re
import subprocess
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


def build_mode(root: Path, event_name: str, event_path: Path) -> str:
    if event_name != "pull_request":
        return "full"
    try:
        event = json.loads(event_path.read_text(encoding="utf-8"))
        pr = event["pull_request"]
        base, head = pr["base"]["sha"], pr["head"]["sha"]
        if not all(
            isinstance(sha, str) and re.fullmatch(r"[0-9a-f]{40}", sha)
            for sha in (base, head)
        ):
            return "full"
        # Actions checks out the PR test-merge commit. Do not classify a
        # different revision, a stale base, or an unexpected checkout.
        parents = git(root, "rev-list", "--parents", "-n", "1", "HEAD").split()
        if len(parents) != 3 or parents[1:] != [base.encode(), head.encode()]:
            return "full"
        raw = git(
            root, "diff", "--raw", "-z", "--no-renames", "--no-ext-diff",
            "--no-abbrev", "--ignore-submodules=none", base, "HEAD", "--",
        )
        return "docs-only" if documentation_diff(raw) else "full"
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        return "full"


def main() -> None:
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
