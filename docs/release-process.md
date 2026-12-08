# Release Process

This repository uses the Base release contract. The machine-readable release
metadata lives in `base_manifest.yaml`; the guarded `basectl release`
commands use that contract for readiness checks, notes, tags, and GitHub
Releases.

Beacon's version in `VERSION` is independent of the Base Bash version in
`base-bash-libs.lock`. A Beacon release may embed an unchanged framework
release, and a framework pin update does not publish Beacon by itself.

## Standalone Artifact Gate

Artifact tests require the independent pinned SPDX validator. Python 3.13 is the
supported validator runtime for the current hash lock, matching CI. Install
Python 3.13 so `python3.13` is available, then create a virtual environment and
point the tests at that interpreter:

```bash
python3.13 -m venv /tmp/beacon-spdx-validator
/tmp/beacon-spdx-validator/bin/pip install --require-hashes -r tests/requirements-artifacts.txt
export SPDX_VALIDATOR_PYTHON=/tmp/beacon-spdx-validator/bin/python
```

The pinned dependencies do not support Python 3.15: `beartype==0.22.9` imports
`typing.no_type_check_decorator`, which was removed in Python 3.15. The named
`python3.13` command above also works when the host's default `python3` is 3.15.
Both `tests/validate.sh` and `tests/release-artifact.sh` check the parser and
semantic-validator imports before running validation or building artifacts.
If either import fails, they report one diagnostic line naming Python 3.13 and
this recipe, with `basectl setup` guidance for a missing project environment and
`SPDX_VALIDATOR_PYTHON` guidance for the prepared interpreter. A failed preflight
leaves no artifact-test temporary directory behind.

The requirements file is a generated lock for the direct SPDX validator and
all of its transitive dependencies. It includes hashes for the supported
macOS and Linux distributions, so CI and local validation consume the same
reviewable input. Refresh it only as a deliberate dependency update: resolve
from the direct requirement with a universal Python 3.10-compatible,
binary-only hash compile, review
every version and hash change, and then verify installation with
`--require-hashes` on both supported platforms. For example:

```bash
uv pip compile --universal --python-version 3.10 --generate-hashes --only-binary=:all: \
  --no-header \
  --output-file tests/requirements-artifacts.txt \
  tests/requirements-artifacts.in
```

`base_manifest.yaml` points to `tests/requirements-artifacts.in` because Base
setup accepts direct `name==version` declarations, while CI and the explicit
validator setup above consume the fully hashed transitive lock. Base setup
intentionally installs the direct `.in` declarations without hashes; hash
enforcement applies to CI and the explicit validator environment above.

The test gate requires zero semantic validation messages from spdx-tools 0.8.5.
The generator uses only Python's standard library and remains offline. SHA1 is
included for SPDX 2.3 interoperability; SHA256 remains the integrity checksum.
Package verification codes and CONTAINS relationships partition application
files and embedded framework files without claiming per-file license analysis.

From the clean release commit, build the four assets without publishing them:

```bash
./scripts/release-artifact build --version X.Y.Z --output /tmp/beacon-release-a
./scripts/release-artifact build --version X.Y.Z --output /tmp/beacon-release-b
diff -r /tmp/beacon-release-a /tmp/beacon-release-b
./scripts/release-artifact verify /tmp/beacon-release-a
./scripts/release-artifact verify /tmp/beacon-release-a --trusted-smoke
```

The directory contains:

- `beacon-vX.Y.Z.tar.gz`, the standalone Beacon application, fixtures, and
  verified vendored Base Bash package;
- `beacon-vX.Y.Z.SHA256SUMS`, covering the archive and both JSON documents;
- `beacon-vX.Y.Z.spdx.json`, recording Beacon and framework package identity;
- `beacon-vX.Y.Z.provenance.json`, binding the archive to the clean Beacon
  source commit and immutable Base Bash commit.

Timestamps are fixed at 1980-01-01 00:00:00 UTC regardless of the caller's
timezone. CI compares the complete four-asset set built under UTC and
Asia/Kolkata. Filename ordering uses `LC_ALL=C`; payload filenames are
repository-controlled. Reproducibility is checked within each supported toolchain
(GNU tar on Ubuntu, BSD tar on macOS), not promised byte-for-byte across different
tar implementations or versions. Existing published assets are never replaced.

The default verifier never executes payload code. It rejects missing, extra,
renamed, or modified assets; duplicate JSON keys; inconsistent SPDX inventories,
checksums, packages or relationships; and incorrect provenance subjects or source
dependencies. Every archive header is checked before extraction: only unique,
canonical regular files with mode 0644/0755 are supported, with no links, special
files, sparse files or extended headers. Limits are 10,000 entries, 16 MiB per file,
and 128 MiB total uncompressed content. Vendor inventory and identity are checked
without executing the vendored verifier.

This proves internal consistency, not publisher authenticity. Obtain assets and
the verifier from a trusted release/source. Only then use `--trusted-smoke`, which
additionally executes bundled vendor checks and Beacon status, dry-run, collection,
and verification. Local build tests explicitly opt in for their own artifacts.
CI builds the
set twice and verifies it on Ubuntu and macOS. The build and verifier are local
preparation tools: they never create a tag, GitHub Release, or network request.

## Standard Sequence

1. Create or choose a release issue and keep its Project metadata current.
2. Create a release-preparation branch and dedicated worktree from
   `origin/main`.
3. Update `VERSION` and `CHANGELOG.md`. Beacon's README has no separate release
   reference; do not add a synthetic one. For the first release, create the
   dated `## [0.1.0] - YYYY-MM-DD` section from the relevant `[Unreleased]`
   entries, then leave a fresh `[Unreleased]` heading for subsequent work.
   Ordinary pull requests remain under `[Unreleased]`; only release-preparation
   work changes the published version.
4. Read [`ci-required-checks.md`](ci-required-checks.md) and confirm the exact
   `Required consumer and artifact validation` aggregate is green; it is the
   intended release-preparation merge gate. [Issue #37](https://github.com/basefoundry/base-bash-libs-demo/issues/37)
   tracks the separate ruleset update that will enforce this aggregate after
   its exact context is configured and read back. Run the repository
   validation command, `git diff --check`, and the standalone artifact gate
   above. Review the generated SBOM, provenance, and release notes prepared from
    `docs/release-notes-template.md`.
5. Open and merge the release-preparation pull request.
6. Sync local `main`, then inspect the release:

   ```bash
   basectl release check --version X.Y.Z
   basectl release plan --version X.Y.Z
   basectl release notes --version X.Y.Z
   basectl release publish --version X.Y.Z --dry-run
   ```

7. Publish only after the checks pass. Use `--yes` only from a trusted
   non-interactive release shell:

   ```bash
   basectl release publish --version X.Y.Z --yes
   ```

8. Verify the annotated tag and GitHub Release for `basefoundry/base-bash-libs-demo`.
9. Complete every declared downstream handoff. For Homebrew, update the tap
   formula to the published archive and checksum, run the formula tests and
   audit, publish required bottles, and verify install and upgrade paths. If a
   downstream repository pins this project by commit, update and validate that
   pin after the release.
10. Record the release and downstream URLs on the release issue, then remove
    the release worktree and merged branches when safe.

If verification fails before publication, discard the generated directory,
fix the release-preparation branch, and rebuild from a clean commit. Never
replace an asset on an existing tag. After publication, roll downstream users
back to the preceding immutable release and publish a corrected patch release;
do not rewrite the tag or its assets.

## Repository Contract

- Project: `base-bash-libs-demo`
- GitHub repository: `basefoundry/base-bash-libs-demo`
- Version file: `VERSION`
- Changelog: `CHANGELOG.md`
- Tag prefix: `v`

Do not publish a release when the repository is dirty, the version metadata is
inconsistent, the changelog section is missing, or a required downstream handoff
has not been identified.

Building or verifying artifacts is not authorization to publish them. Keep
`basectl release publish` behind the explicit approval in step 7.
