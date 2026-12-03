#!/bin/bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
run_dir="$(mktemp -d "${TMPDIR:-/tmp}/horos-dicom-buffer.XXXXXX")"
trap 'rm -rf "$run_dir"' EXIT

clang -std=c11 -Wall -Wextra -Werror \
    "$script_dir/dicom-buffer-test.c" -o "$run_dir/dicom-buffer-test"
"$run_dir/dicom-buffer-test"
echo "DICOM buffer boundary checks passed"
