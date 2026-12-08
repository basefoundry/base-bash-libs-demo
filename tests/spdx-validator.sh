#!/usr/bin/env bash

spdx_validator_preflight() {
    local spdx_validator_python="${SPDX_VALIDATOR_PYTHON:-python3}"

    if ! "$spdx_validator_python" - > /dev/null 2>&1 <<'PY'
from spdx_tools.spdx.parser.parse_anything import parse_file
from spdx_tools.spdx.validation.document_validator import validate_full_spdx_document
PY
    then
        printf 'The pinned SPDX validator is unavailable through %s. The hash-locked validator needs Python 3.13 (matching CI); its pinned dependencies do not import on Python 3.15. Run "basectl setup base-bash-libs-demo" for a missing project environment, or follow docs/release-process.md#standalone-artifact-gate and set SPDX_VALIDATOR_PYTHON to the prepared interpreter.\n' \
            "$spdx_validator_python" >&2
        return 1
    fi
    export SPDX_VALIDATOR_PYTHON="$spdx_validator_python"
}
