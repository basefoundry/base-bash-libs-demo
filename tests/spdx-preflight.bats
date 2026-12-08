#!/usr/bin/env bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)"
    cd "$REPO_ROOT" || return 1
    TEST_ROOT="$BATS_TEST_TMPDIR/spdx preflight"
    TEST_PYTHON="${SPDX_VALIDATOR_PYTHON:-python3}"
    mkdir -p "$TEST_ROOT/tmp" "$TEST_ROOT/stub/spdx_tools"
    : > "$TEST_ROOT/stub/spdx_tools/__init__.py"
    cat > "$TEST_ROOT/stub-python" <<'SH'
#!/usr/bin/env bash
export PYTHONPATH="$SPDX_PREFLIGHT_STUB_ROOT"
export PYTHONDONTWRITEBYTECODE=1
exec "$SPDX_PREFLIGHT_REAL_PYTHON" "$@"
SH
    chmod +x "$TEST_ROOT/stub-python"
    export SPDX_PREFLIGHT_REAL_PYTHON="$TEST_PYTHON"
    export SPDX_PREFLIGHT_STUB_ROOT="$TEST_ROOT/stub"
}

check_failed_preflight() {
    local entry_point="$1" interpreter="$2"

    # Keep tracing separate from the diagnostic, and detect attempted builds
    # even if no artifact is produced. validate.sh runs an untraced child,
    # so its cases also reject the child invocation.
    run env SPDX_VALIDATOR_PYTHON="$interpreter" TMPDIR="$TEST_ROOT/tmp" \
        BASH_XTRACEFD=9 bash -x "$REPO_ROOT/$entry_point" 9> "$TEST_ROOT/trace"
    [ "$status" -eq 1 ]
    [[ "$output" != *$'\n'* ]]
    [[ "$output" == *"Python 3.13"* ]]
    [[ "$output" == *"docs/release-process.md#standalone-artifact-gate"* ]]
    [[ "$output" == *"basectl setup base-bash-libs-demo"* ]]
    [[ "$output" == *"SPDX_VALIDATOR_PYTHON"* ]]
    if grep -Eq 'scripts/release-artifact.* build([[:space:]]|$)' "$TEST_ROOT/trace"; then
        printf 'Artifact building started after a failed SPDX preflight.\n' >&2
        return 1
    fi
    if [[ "$entry_point" == tests/validate.sh ]] &&
        grep -Eq '^\++ \./tests/release-artifact\.sh([[:space:]]|$)' "$TEST_ROOT/trace"; then
        printf 'Artifact validation started after a failed SPDX preflight.\n' >&2
        return 1
    fi
    if [[ "$entry_point" == tests/release-artifact.sh ]]; then
        [ -z "$(find "$TEST_ROOT/tmp" -mindepth 1 -print -quit)" ]
    fi
}

check_stub() {
    run "$TEST_ROOT/stub-python" -c 'import spdx_tools'
    [ "$status" -eq 0 ]
    run "$TEST_ROOT/stub-python" -c \
        'from spdx_tools.spdx.parser.parse_anything import parse_file'
    [ "$status" -eq 1 ]
    run "$TEST_ROOT/stub-python" -c \
        'from spdx_tools.spdx.validation.document_validator import validate_full_spdx_document'
    [ "$status" -eq 1 ]
}

@test "validation rejects a missing SPDX interpreter before artifact building" {
    check_failed_preflight tests/validate.sh "$TEST_ROOT/missing-python"
}

@test "validation rejects an importable but unusable SPDX package" {
    check_stub
    check_failed_preflight tests/validate.sh "$TEST_ROOT/stub-python"
}

@test "standalone artifacts reject a missing SPDX interpreter without leaking temp state" {
    check_failed_preflight tests/release-artifact.sh "$TEST_ROOT/missing-python"
}

@test "standalone artifacts reject an importable but unusable SPDX package" {
    check_stub
    check_failed_preflight tests/release-artifact.sh "$TEST_ROOT/stub-python"
}
