#!/bin/bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
run_dir="$(mktemp -d "${TMPDIR:-/tmp}/horos-roi-archive.XXXXXX")"
trap 'rm -rf "$run_dir"' EXIT

clang -framework Foundation -Wno-deprecated-declarations \
    "$script_dir/roi-archive-test.m" -o "$run_dir/roi-archive-test"
"$run_dir/roi-archive-test" "$run_dir/roi.archive"
echo "ROI archive checks passed"
