---
name: multi-agent-worktrees
description: Discover and coordinate isolated worktrees across agents, reconcile ownership and overlapping tasks, and safely hand off or retire eligible workspaces
---

# Multi-Agent Worktrees

Apply the [local Git workspace and concurrency standard](https://github.com/hackelia-micrantha/.github/blob/main/docs/standards/local-git-workspaces.md), repository-local guidance and existing effect authority. Detect before allocating: one active writer per branch/worktree; no shared primary checkout fallback. Worktree coordination is not a sandbox/security boundary.

**Normative acceptance gate:** The host-wide/native-root and parked-checkout retirement rules below are proposed in [public workspace standard #250](https://github.com/hackelia-micrantha/.github/pull/250), not current authority while that proposal is pending. Before applying any changed lifecycle behavior, verify the applicable public standard has been accepted on authoritative main, review the actual receiving revision for compatibility with these instructions, and preserve stricter repository-local policy and explicit effect authority. Until that reconciliation succeeds, use the currently accepted repository-local `<primary>/.worktrees/<task-id>` placement for new worktrees (or an independently established applicable exception); only inspect other roots read-only, do not adopt or migrate them. In particular, keep detached, unique-history, dirty, locked, uncertain, in-progress and unobservably busy workspaces protected; do not release parked checkouts merely because their refs are recoverable. Apply only cleanup already permitted under the current standard with explicit scope. If the accepted result is missing, differs materially, or cannot be verified, keep the stricter existing restrictions and report the blocked transition. Read-only inventory, overlap classification and qualification design remain available; candidate review, GitHub mergeability and a tool's native options are not acceptance or activation.

## Layout

Use the operator's declared workspace root when available. On a workstation with a declared ~/Projects workspace, prefer this host-wide layout:

```text
~/Projects/.worktrees/
  codex/                          # Codex-native owner
  opencode/                       # OpenCode-native owner
  hermes/                         # only if supported/configured by that owner
  managed/<repository-identity>/<task-id>/
~/Projects/.archive/<repository-identity>/
```

Use a collision-safe normalized repository identity, distinguishing remotes/forks and separate trust boundaries, and a stable task/issue/PR identifier with an actor/session suffix when needed. Resolve and validate actual directories, path containment, symlink components, ownership and uniqueness; never concatenate an arbitrary ref name or remote URL into a path. Existing ~/.local/src/worktrees, repository-local .worktrees, and native runtime-owned layouts may remain in place. A declared project-local exception takes precedence; do not migrate existing trees to conform. For project-local worktree directories use local Git exclusions/equivalent ignore policy; external roots need no such directory exclusion. Do not commit incidental ignore changes.

## 1. Discover and coordinate before effects

Use Git as the source of registration and exact HEAD, including worktrees outside any convention. From the candidate repository, inspect:

```sh
git rev-parse --show-toplevel
git rev-parse --absolute-git-dir
git rev-parse --git-common-dir
git rev-parse --show-superproject-working-tree
git worktree list --porcelain
```

Resolve the common directory physically and distinguish submodules from linked worktrees. Use a path-safe parser (prefer porcelain -z when supported); do not split paths on whitespace or rely on branch-name globbing. Inspect all registered entries, including detached, locked and prunable trees. Identify the canonical primary and current authoritative base, task/issue/PR, exact HEAD, ownership and activity (native session record, current process and locks where observable), dirty state including untracked/ignored files, unique history and retention obligations. Inspect local/remote divergence from current available evidence; remote access and mutations are separately governed.

- If already in a verified worktree owned by this task, reuse it; if ownership/base is uncertain, stop affected mutation and reconcile.
- If another writer owns a related branch/task, do not create a competing writer or join it without explicit validated handoff. Compare objective, acceptance criteria, changed paths/behaviour, shared contract/build inputs and candidate evidence. Equivalent work needs one selected owner; complementary work uses normal integration; unresolved conflicting work remains protected.
- Use independent detached snapshots for read-only review where applicable, not another author's working state. A busy/locked/unknown tree, missing history, inaccessible status, or expired heartbeat is not disposable.

## 2. Allocate with native owner or Git

Prefer a qualified native tool lifecycle when it serves the task and preserves required boundaries. Verify the installed version, documented location setting, actual registered path and ownership, authoritative base and safe cleanup/restore behaviour before relying on it. If its location cannot be configured, record the exception rather than relocating its trees. Tool-native internal operations may bypass agent prompts/hooks; a skill is not enforcement.

| Tool/surface | Native capability to qualify | Safe use |
| --- | --- | --- |
| Codex desktop/remote host | [Worktree root and native cleanup](https://learn.chatgpt.com/docs/environments/git-worktrees); operator-selected root under Projects/.worktrees/codex where supported | Detect an already-provisioned worktree rather than creating another. Do not move/remove managed trees directly, rely on a snapshot as complete recovery, or treat an archive/idle event as retirement authority. Qualify recovery and protected data before adopting automatic deletion. |
| Codex CLI | Inspect its actual installed help/config and session/workspace mechanism | For externally managed allocation, start in the verified isolated tree. Do not assume desktop root settings apply to CLI or all versions. |
| OpenCode | [worktree.directory](https://opencode.ai/docs/config/#worktrees) identifies the parent for new local worktrees in current upstream; confirm effective configuration/precedence and version | If supported, operator may use ~/Projects/.worktrees/opencode. Keep older/externally allocated trees under their recorded owner. No extra plugin/wrapper merely to set a directory. |
| Hermes | [Git worktree guide](https://github.com/NousResearch/hermes-agent/blob/main/apps/docs/content/en/user-guide/git-worktrees.md) describes native -w and repository-local worktrees, and running in an existing tree | Prefer a preallocated managed worktree when host-wide placement is required and supported for the task; otherwise preserve the native location exception. Verify disk admission, delegation and cleanup/restore behaviour on the installed version. Native archives may omit ignored files and native sweeps may retire refs; do not enable/trigger automatic prune until compatible and separately authorized. |

These upstream capabilities are not proof that an installed version implements them; report unsupported/unverified features. Use existing managed configuration, read-only lifecycle integration and owner-approved settings; no automatic config edits, new daemon, installation, or activation.

For cooperative allocation using Git, bind a clean baseline and unique branch per task, ensure available disk and existing resource admission, coordinate ref allocation under the canonical common-directory convention, and validate a new, absent target path. Example **after** those checks and task-scoped allocation authorization:

```sh
git -C "$primary" worktree add -b "$branch" "$target" "$base_sha"
```

Revalidate registration, exact HEAD and branch, common directory, isolated ownership and the untouched primary after creation. Do not use force or steal an existing branch. On failure, read back actual state, report the blocker and stop. Never fall back to mutating the primary or another writer's workspace.

## 3. Work and session evidence

Use repository-native setup, build/test and follow-up cleanup within authorized scope; avoid automatic package installs, builds or arbitrary hooks from repository files. Preserve exact input/result and original test verdict; keep logs/artifacts until consumed. Task-local mutable outputs stay isolated; share only verified concurrency-safe caches.

Prefer the existing native session identity and execution/work-item reference for ownership. If the cooperative .worktree-session sentinel convention is already used, treat it as optional advisory metadata: write/update only in the current verified owned worktree, with a locally ignored, untracked sentinel path (verify with git check-ignore and index inspection; the enclosing directory being excluded is not sufficient). Use a real owner/session identifier, observed PID when available, creation/heartbeat time and status in valid JSON; never write another owner's record, credentials or private objective text. An expired heartbeat, PID without corroboration, missing record or completion marker is only a signal to inspect; not proof of inactivity or permission to delete. No new heartbeat daemon or registry.

## 4. Closeout and retirement

1. Preserve exact candidate revision and dirty/non-Git state, task linkage, required evidence, and actual ownership status. A session ending or test passing does not establish integration. Reconcile local commits/changes against the current PR, issue and admitted result (including squash/rewrite; look for post-PR changes). Keep or recover unique value before any supersession.
2. Classify active, recoverable, parked, integrated, superseded, obsolete or indeterminate; record protected state separately. Park on a verified recoverable branch/ref and existing work-item reference where allowed; retiring a checkout does not retire its branch. If unique artifacts must be retained, use the declared .archive with an authorized recovery mapping and verified restoration, not unnecessary whole clones. A Git bundle does not capture working-tree-only data; verify ignored files, submodules, stashes, local-only refs and evidence. Do not copy confidential material to public refs or an unapproved destination.
3. Read-only inventory and proposals may occur at lifecycle checkpoints. Only with explicit scoped cleanup authority, proven inactivity, exact unchanged ownership/path/HEAD and verified recovery, retire through the native lifecycle owner or non-forced Git removal of an eligible cooperatively managed worktree. Check ignored files independently: non-forced removal can still discard ignored data. Remove only the current task's known transient metadata if authorized and needed. Recheck state immediately before effects; do not raw-move a linked tree or edit Git pointers.
4. Use non-forced git branch -d only when branch retirement is separately authorized and proven integrated. Preserve open PR, parked, protected/release branches and uncertain history. Never force-remove, force-delete branches, reset hard, sweep directories, evict shared caches/stores or delete remote refs. Keep unresolved or failed cleanup protected. Native cleanup must not be allowed to bypass these requirements.
5. Verify registration, paths, refs and recovery after each authorized batch; report actual allocated/free-space delta rather than bytes merely relocated. At disk pressure prioritize regenerable task-owned outputs using existing repo cleanup before completed tree retirement. Do not use age or low space as mutation authority.

## Report

Return canonical repository/worktree identities; ownership and relevant task/PR; exact revision/baseline and dirty state; overlapping or conflicting work; active/protected/parked/integrated and unresolved dispositions; authorized operations, recovery and actual disk delta; installed capability/coverage gaps and next safe action. Separate observed facts from inference. A native unsupported feature, permission failure, failed cleanup, or uncertain recovery is a blocker for that effect, not reason to bypass isolation.
