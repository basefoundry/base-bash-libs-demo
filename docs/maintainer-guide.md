# Beacon maintainer guide

These procedures support contributors and release owners. Start with
[Base-free local validation](../CONTRIBUTING.md#local-validation-without-base)
when Base is not installed; it runs the same repository gate.

## Development

Install BATS and ShellCheck, then let Base install the declared artifact-test
requirement and run the full gate:

```bash
basectl setup base-bash-libs-demo
basectl test base-bash-libs-demo
```

The setup command reads `test.requirements` from `base_manifest.yaml` and
installs the pinned `spdx-tools` validator used by standalone artifact tests.
Use Python 3.13 for the validator, matching CI; the pinned dependencies do not
support Python 3.15. For direct test-script invocations or a project environment
with an incompatible Python, follow the
[Python 3.13 validator setup](release-process.md#standalone-artifact-gate),
which exports `SPDX_VALIDATOR_PYTHON` to the prepared interpreter.

CI runs the full suite on Ubuntu and macOS with Homebrew Bash, plus a
network-disabled smoke test on the exact minimum Bash 4.2.53 runtime.

## Standalone release artifacts

Beacon has its own version and release lifecycle, independent of the embedded
Base Bash version. From a clean checkout whose `VERSION` matches the requested
version, build and verify the deterministic four-file artifact set locally:

```bash
release_version=X.Y.Z
release_output=/tmp/beacon-release-$release_version
./scripts/release-artifact build --version "$release_version" --output "$release_output"
./scripts/release-artifact verify "$release_output"
./scripts/release-artifact verify "$release_output" --trusted-smoke
```

The output contains the standalone archive, SHA-256 manifest, SPDX SBOM, and
SLSA-style provenance. Default verification does not execute payload code; the
`--trusted-smoke` option explicitly runs checks from a trusted artifact. Internal
consistency is not proof of publisher authenticity. The archive carries both Beacon source identity and the
distinct vendored framework identity. These commands do not tag, publish, or
use the network; release publication always requires a separate authorized
maintainer action. See the [release process](release-process.md).

## Framework compatibility

The scheduled `Framework Compatibility` workflow tests both the immutable
v2.0.0 rollback baseline and the committed v2.2.0 release on Ubuntu and macOS.
Manual dispatch can test one explicit Base Bash release tag or full commit
without changing Beacon's committed default package. The same black-box
contract is available locally:

```bash
./tests/candidate-smoke.sh /path/to/base-bash-libs-candidate
```

See [framework compatibility and pin updates](framework-updates.md) for
the immutable-input rules, reviewed pin-update procedure, and rollback path.

## Base

This repository is managed by [Base](https://github.com/basefoundry/base).

Common commands:

```bash
basectl setup base-bash-libs-demo
basectl check base-bash-libs-demo
basectl doctor base-bash-libs-demo
basectl test base-bash-libs-demo
```

Base manages this repository's development workflow. It is not a Beacon or
Base Bash runtime dependency.

