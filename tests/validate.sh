#!/usr/bin/env bash

required_files=(
    README.md
    VERSION
    CHANGELOG.md
    CONTRIBUTING.md
    .github/pull_request_template.md
    .github/base-project.yml
    LICENSE
    base_manifest.yaml
    .github/actions/setup-spdx-validator/action.yml
    .github/workflows/issue-branch-policy.yml
    .github/workflows/project-intake.yml
    .github/workflows/tests.yml
    .github/workflows/required-checks.yml
    base-bash-libs.lock
    bin/beacon
    examples/minimal-cli
    lib/beacon.sh
    scripts/release-artifact
    scripts/artifact-evidence.py
    scripts/resolve-framework-ref
    tests/requirements-artifacts.txt
    tests/requirements-artifacts.in
    tests/validate-spdx.py
    tests/artifact-evidence.py
    scripts/verify-vendor
    tests/beacon.bats
    tests/lifecycle.bats
    tests/bash-42-smoke.sh
    tests/candidate-smoke.sh
    tests/candidate.bats
    tests/vendor.bats
    tests/framework-ref.bats
    tests/docs-examples.sh
    tests/docs-contracts.sh
    tests/external-consumer-walkthrough.sh
    tests/minimal-consumer.sh
    tests/release-artifact.sh
    docs/five-minute-tutorial.md
    docs/why-base-bash-libs.md
    docs/should-i-use-base-bash-libs.md
    docs/README.md
    docs/use-in-your-project.md
    docs/lifecycle-and-automation.md
    docs/framework-updates.md
    docs/ci-required-checks.md
    docs/release-notes-template.md
    .github/workflows/framework-compatibility.yml
    vendor/base-bash-libs/MANIFEST.sha256
    vendor/base-bash-libs/lib/bash/base-bash-libs.release
)

for file in "${required_files[@]}"; do
    [[ -f "$file" ]] || {
        printf 'Missing required file: %s\n' "$file" >&2
        exit 1
    }
done

artifact_requirements_input=tests/requirements-artifacts.in
artifact_requirements_lock=tests/requirements-artifacts.txt
while IFS= read -r requirement || [[ -n "$requirement" ]]; do
    [[ -z "$requirement" || "$requirement" == \#* ]] && continue
    if ! awk -v requirement="$requirement" '
        index($0, requirement) == 1 {
            suffix = substr($0, length(requirement) + 1)
            if (suffix == "" || suffix ~ /^[[:space:]]+\\$/) {
                found = 1
            }
        }
        END { exit !found }
    ' "$artifact_requirements_lock"; then
        printf 'Artifact lock is missing direct requirement: %s\n' "$requirement" >&2
        exit 1
    fi
done < "$artifact_requirements_input"

for executable in bin/beacon examples/minimal-cli scripts/release-artifact scripts/verify-vendor scripts/resolve-framework-ref tests/validate.sh tests/bash-42-smoke.sh tests/candidate-smoke.sh tests/docs-examples.sh tests/docs-contracts.sh tests/external-consumer-walkthrough.sh tests/minimal-consumer.sh tests/release-artifact.sh; do
    [[ -x "$executable" ]] || {
        printf 'Expected executable file: %s\n' "$executable" >&2
        exit 1
    }
done

validate_spdx_python="${SPDX_VALIDATOR_PYTHON:-python3}"
if ! "$validate_spdx_python" - > /dev/null 2>&1 <<'PY'
from spdx_tools.spdx.parser.parse_anything import parse_file
from spdx_tools.spdx.validation.document_validator import validate_full_spdx_document
PY
then
    printf 'The pinned SPDX validator is unavailable through %s. Run "basectl setup base-bash-libs-demo" or set SPDX_VALIDATOR_PYTHON to the prepared interpreter.\n' \
        "$validate_spdx_python" >&2
    exit 1
fi
export SPDX_VALIDATOR_PYTHON="$validate_spdx_python"

./scripts/verify-vendor || exit $?

command -v shellcheck > /dev/null 2>&1 || {
    printf 'shellcheck is required.\n' >&2
    exit 1
}
shellcheck bin/beacon examples/minimal-cli lib/beacon.sh scripts/release-artifact scripts/verify-vendor scripts/resolve-framework-ref tests/validate.sh tests/bash-42-smoke.sh tests/candidate-smoke.sh tests/docs-examples.sh tests/docs-before-after.sh tests/docs-contracts.sh tests/external-consumer-walkthrough.sh tests/minimal-consumer.sh tests/release-artifact.sh || exit $?

./tests/docs-examples.sh || exit $?
./tests/docs-contracts.sh || exit $?
./tests/external-consumer-walkthrough.sh || exit $?
./tests/minimal-consumer.sh || exit $?

command -v bats > /dev/null 2>&1 || {
    printf 'bats is required.\n' >&2
    exit 1
}
bats tests/beacon.bats tests/lifecycle.bats tests/candidate.bats tests/vendor.bats tests/framework-ref.bats || exit $?

./tests/bash-42-smoke.sh || exit $?
./tests/candidate-smoke.sh "$PWD/vendor/base-bash-libs" || exit $?
./tests/release-artifact.sh || exit $?

printf 'Repository and Beacon validation passed.\n'
