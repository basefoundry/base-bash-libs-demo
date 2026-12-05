# Contributing to base-bash-libs-demo

Thank you for improving this project.

## Workflow

1. Create or choose a GitHub issue before starting implementation work.
2. Use exactly one standard issue category label: `bug`, `enhancement`,
   `documentation`, `ci`, or `security`.
3. Create an issue-backed branch:

   ```text
   <category>/<issue>-<YYYYMMDD>-<slug>
   ```

   The category prefix must match the issue's single standard category label.
   This branch shape is tool-independent; `feat/`, `agent/`, `codex/`, and
   bare issue-number prefixes are invalid.

4. Use a dedicated Git worktree for each pull request so the main checkout can
   stay on the default branch:

   ```bash
   git fetch origin
   git worktree add -b <branch> ../base-bash-libs-demo-worktrees/<slug> origin/<default-branch>
   ```

5. If the issue is in the repository Project, move it to `In Progress` before
   branch work begins. Leave it in `In Progress` while the pull request is
   open; this repository intentionally does not use `In Review`. A merged pull
   request moves it to `Done`, while an unmerged closed pull request returns it
   to `Ready`.
6. Keep the pull request scoped to the issue and link it with
   `Fixes #<issue>` or `Closes #<issue>` when merge should close the issue.
7. Run the project checks before opening or updating a pull request.
8. Update `CHANGELOG.md` only for notable user-visible or release-worthy
   changes.
9. After merge, sync the default branch, remove the worktree, and delete merged
   local and remote branches when safe:

   ```bash
   git pull --ff-only origin <default-branch>
   git worktree remove ../base-bash-libs-demo-worktrees/<slug>
   git branch -d <branch>
   git push origin --delete <branch>
   ```

Useful commands:

```bash
basectl check base-bash-libs-demo
basectl doctor base-bash-libs-demo
basectl setup base-bash-libs-demo
basectl test base-bash-libs-demo
```

The repository manifest declares the pinned artifact-test dependency in
`test.requirements`. Run setup before testing so the SPDX validator is installed
in the project environment. Use Python 3.13 for the validator, matching CI; the
pinned dependencies do not support Python 3.15. For direct test-script invocations
or a project environment with an incompatible Python, follow the
[Python 3.13 validator setup](docs/release-process.md#standalone-artifact-gate)
and set `SPDX_VALIDATOR_PYTHON` to that prepared interpreter.

Because `test.requirements` contributes to the manifest trust identity, adding or
changing that file makes existing `basectl trust allow` approvals stale. Review
the new dependency and re-run the suggested trust approval command before
running `basectl test`.

Before merging release-preparation work, confirm the exact
`Required consumer and artifact validation` aggregate described in
[`docs/ci-required-checks.md`](docs/ci-required-checks.md) is green. It is the
intended repository gate for the pull request; [issue #37](https://github.com/basefoundry/base-bash-libs-demo/issues/37)
tracks enabling it as an enforced required ruleset check after the exact
context is configured and read back.

## AI Context Maintenance

Start AI-assisted orientation with [.ai-context/INDEX.md](.ai-context/INDEX.md).
Maintain these curated summaries alongside meaningful changes to product scope,
architecture, commands, or contributor workflows. Canonical docs and code remain
the source of truth; update the pack when they disagree. State context impact in
the PR, including a reason when no update is needed. Typo-only and internal changes
without behavioral or architectural impact usually need no context update.

Validate changes with `basectl export-context --list-files` and
`basectl export-context --print` from the checkout, plus `git diff --check`.
Keep the pack self-contained enough for offline reading, free of secrets and
private runtime data, and independent of generated timestamps or export bundles.
