# Beacon in five minutes

This tutorial starts from a fresh clone and exercises Beacon entirely offline.
It reads the committed fixture workspace, writes only beneath a temporary
directory, and removes that directory when it finishes. Use Bash 4.2.53 or newer;
on macOS, `bin/beacon` discovers a supported Homebrew Bash automatically.

Run the following block from the repository root. The repository test suite
extracts and executes this exact block, so the walkthrough cannot silently
drift away from the application.

<!-- BEGIN RUNNABLE TUTORIAL -->
```bash
set -eu

tutorial_root="$(mktemp -d "${TMPDIR:-/tmp}/beacon-tutorial.XXXXXX")"
trap 'rm -rf "$tutorial_root"' EXIT
tutorial_output="$tutorial_root/beacon-support"

./bin/beacon status | tee "$tutorial_root/status.txt"
grep -F 'workspace_ready=yes' "$tutorial_root/status.txt"
grep -F 'framework_version=2.2.0' "$tutorial_root/status.txt"

./bin/beacon plan --output "$tutorial_output" | tee "$tutorial_root/plan.txt"
grep -F 'include=config/app.env' "$tutorial_root/plan.txt"
grep -F 'redact_keys=TOKEN,SECRET,PASSWORD' "$tutorial_root/plan.txt"

./bin/beacon collect --dry-run --output "$tutorial_output"
test ! -e "$tutorial_output"

./bin/beacon collect --output "$tutorial_output"
./bin/beacon verify --output "$tutorial_output" | tee "$tutorial_root/verify.txt"
grep -F 'verified=true' "$tutorial_root/verify.txt"
grep -R -F '[REDACTED]' "$tutorial_output/files"
if grep -R -F 'demo-token-123' "$tutorial_output"; then exit 1; fi

./scripts/verify-vendor
```
<!-- END RUNNABLE TUTORIAL -->

## What just happened

1. `status` checked the consumer fixture and reported the immutable Base Bash
   release identity. The version, full commit, artifact provenance, and
   checksums come from the committed package and `base-bash-libs.lock`, not an
   ambient framework checkout.
2. `plan` resolved Beacon's application configuration and listed the selected
   inputs and redaction policy without changing the filesystem.
3. `collect --dry-run` exercised Base Bash's standard dry-run lifecycle while
   Beacon proved that it created no output.
4. `collect` staged the selected files, applied Beacon's redaction rules,
   generated a checksum manifest, and moved the completed bundle into place.
5. `verify` checked every manifest entry and confirmed that configured fixture
   secrets were absent. The final vendor check independently revalidated the
   committed framework package and release evidence.

## The framework and application boundary

Beacon imports only the released `cli`, `app`, `file`, `git`, `str`, and `list`
modules through the Base Bash launcher. Base Bash owns CLI parsing, typed
configuration, lifecycle hooks, logging, cleanup registration, safe filesystem
helpers, Git inspection, and package identity. Beacon owns the input list,
support-bundle layout, sensitive-key policy, manifest meaning, and user-facing
commands.

That separation is the main extension rule: add domain policy to
`lib/beacon.sh`, but use documented public functions for reusable runtime
behavior. Do not source files beneath another checkout or call underscore-like
implementation helpers.

The corresponding v2.2.0 references are:

- [Public API reference](https://github.com/basefoundry/base-bash-libs/blob/v2.2.0/docs/api-reference.md)
- [CLI model and parsing](https://github.com/basefoundry/base-bash-libs/blob/v2.2.0/lib/bash/cli/README.md)
- [Application configuration and lifecycle](https://github.com/basefoundry/base-bash-libs/blob/v2.2.0/lib/bash/app/README.md)
- [Immutable pinned consumption](https://github.com/basefoundry/base-bash-libs/blob/v2.2.0/docs/pinned-consumption.md)

## Safe experiments

Change only the fake files under `fixtures/workspace`, or pass a copied
workspace with `--workspace`. Use a new `--output` path for each real
collection because Beacon intentionally refuses to overwrite an existing
bundle. Run `./tests/validate.sh` after changing application policy, commands,
fixtures, or documentation.

Beacon never needs Base, cloud credentials, Docker, or access to the user's
home directory. Network access is needed only when a maintainer deliberately
updates the vendored framework pin in a separate reviewed change.

## Change it: add a command and a typed option

Allow about ten minutes. Work only in a disposable copy, so this exercise does
not add a command to the shipped Beacon. The block below is extracted and run
by `tests/docs-examples.sh`, including help, validation and precedence checks.

The `base_cli_command`, `base_cli_option` and `base_cli_result_get` calls are
Base Bash CLI APIs. `base_app_config_define`, `base_app_config_set_cli`,
`base_app_config_load`, `base_app_config_get` and `base_app_run` are framework
configuration/lifecycle APIs. The `doctor` command, `summary`/`full` choices,
configuration filename and printed result are application policy.

Run this block from the repository root:

<!-- BEGIN RUNNABLE EXTENSION -->
```bash
set -eu

exercise_root="$(mktemp -d "${TMPDIR:-/tmp}/beacon-change-it.XXXXXX")"
trap 'rm -rf "$exercise_root"' EXIT
cp -R bin lib fixtures VERSION vendor "$exercise_root/"

# Append declarations and handlers to the scratch copy, not the real module.
cat >> "$exercise_root/lib/beacon.sh" <<'BEACON_EXTENSION'

base_cli_command beacon doctor "Show the selected diagnostic view" handler=beacon_doctor
base_cli_option beacon doctor doctor_view value --view enum=summary,full \
    help="Diagnostic view" metavar=VIEW
base_app_config_define beacon_policy doctor_view enum \
    enum=summary,full default=summary env=BEACON_DOCTOR_VIEW

beacon_doctor_execute() {
    local requested view
    if base_cli_result_get doctor_view requested 2>/dev/null; then
        base_app_config_set_cli beacon_policy doctor_view "$requested" || return $?
    fi
    base_app_config_load beacon_policy --project "$beacon_project_root/doctor.conf" || return $?
    base_app_config_get beacon_policy doctor_view view || return $?
    printf 'view=%s\n' "$view"
}

beacon_doctor() {
    base_app_run beacon_policy beacon_doctor_execute
}
BEACON_EXTENSION

# Help is generated from the declarations.
"$exercise_root/bin/beacon" doctor --help > "$exercise_root/help.txt"
grep -F -- '--view' "$exercise_root/help.txt"

# The framework rejects an enum value with usage status 2.
if "$exercise_root/bin/beacon" doctor --view unknown > "$exercise_root/error.txt" 2>&1; then
    printf 'Expected an invalid-view usage error.\n' >&2
    exit 1
else
    test "$?" -eq 2
fi
grep -F 'summary' "$exercise_root/error.txt"
grep -F 'full' "$exercise_root/error.txt"

# Effective precedence is CLI > environment > project > default.
: > "$exercise_root/doctor.conf"
test "$("$exercise_root/bin/beacon" doctor)" = 'view=summary'
printf 'doctor_view=full\n' > "$exercise_root/doctor.conf"
test "$("$exercise_root/bin/beacon" doctor)" = 'view=full'
test "$(BEACON_DOCTOR_VIEW=summary "$exercise_root/bin/beacon" doctor)" = 'view=summary'
test "$(BEACON_DOCTOR_VIEW=summary "$exercise_root/bin/beacon" doctor --view full)" = 'view=full'

# Extend the minimal consumer independently with a second command and enum.
cp -p examples/minimal-cli "$exercise_root/minimal-cli"
cat >> "$exercise_root/minimal-cli" <<'MINIMAL_EXTENSION'

base_cli_command starter inspect "Show the selected layout" handler=starter_inspect
base_cli_option starter inspect layout value --layout \
    enum=compact,wide default=compact help="Display layout" metavar=LAYOUT

starter_inspect() {
    local layout
    base_cli_result_get layout layout || return $?
    printf 'layout=%s\n' "$layout"
}
MINIMAL_EXTENSION

exercise_launcher="$exercise_root/vendor/base-bash-libs/bin/base-bash"
"$exercise_launcher" "$exercise_root/minimal-cli" --help > "$exercise_root/minimal-help.txt"
grep -F 'inspect' "$exercise_root/minimal-help.txt"
test "$("$exercise_launcher" "$exercise_root/minimal-cli" inspect)" = 'layout=compact'
test "$("$exercise_launcher" "$exercise_root/minimal-cli" inspect --layout wide)" = 'layout=wide'
test "$("$exercise_launcher" "$exercise_root/minimal-cli" greet Ada)" = 'Hello, Ada!'
if "$exercise_launcher" "$exercise_root/minimal-cli" inspect --layout unknown \
    > "$exercise_root/minimal-error.txt" 2>&1; then
    printf 'Expected an invalid-layout usage error.\n' >&2
    exit 1
else
    test "$?" -eq 2
fi
printf 'Beacon and minimal-consumer extension exercises passed.\n'
```
<!-- END RUNNABLE EXTENSION -->

To keep an extension in a real project, move its declarations beside the other
model/option/configuration declarations and its handlers beside the existing
application handlers. The append-only scratch exercise works because the
launcher loads the complete module before invoking `main`. The original
`examples/minimal-cli` and `lib/beacon.sh` remain unchanged.
