#!/bin/bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
app="${HOROS_APP:-$repo_root/build/Build/Products/Release/Horos.app}"

usage() {
    echo "Usage: $0 [--all | DICOM-file ...]" >&2
    echo "Without arguments, tests a bundled DICOM file. --all tests the seven pinned fixtures." >&2
}

if [[ $# -gt 0 && "$1" == "--help" ]]; then
    usage
    exit 0
fi

if [[ $# -gt 0 && "$1" == "--all" ]]; then
    if [[ $# -ne 1 ]]; then usage; exit 2; fi
    fixtures=(
        "$script_dir/dicom-samples/CT_small.dcm"
        "$script_dir/dicom-samples/MR_small.dcm"
        "$script_dir/dicom-samples/MR_small_RLE.dcm"
        "$script_dir/dicom-samples/MR_small_jp2klossless.dcm"
        "$script_dir/dicom-samples/SC_rgb_rle_2frame.dcm"
        "$script_dir/dicom-samples/US1_J2KI.dcm"
        "$script_dir/dicom-samples/eCT_Supplemental.dcm"
    )
    for fixture in "${fixtures[@]}"; do
        if [[ ! -f "$fixture" ]]; then
            echo "Missing $fixture; run test-data/dicom-samples/download.sh first." >&2
            exit 2
        fi
    done
    (cd "$script_dir/dicom-samples" && shasum -a 256 -c SHA256SUMS)
elif [[ $# -gt 0 ]]; then
    fixtures=("$@")
else
    fixtures=("$repo_root/Horos/Unit Tests/Data/MANIX-IM-0001-0021.dcm")
fi

for fixture in "${fixtures[@]}"; do
    if [[ ! -f "$fixture" ]]; then echo "Missing DICOM file: $fixture" >&2; exit 2; fi
done
if [[ ! -x "$app/Contents/MacOS/Horos" ]]; then
    echo "Missing built Horos app: $app" >&2
    exit 2
fi
for command in osascript osacompile python3 pgrep; do
    if ! command -v "$command" >/dev/null 2>&1; then echo "Missing command: $command" >&2; exit 2; fi
done

# AppleScript addresses Horos by its bundle path. Stop if another Horos process
# exists so a smoke test never sends test files to a user's active database.
if pgrep -x Horos >/dev/null 2>&1; then
    echo "Quit the running Horos instance before starting the smoke test." >&2
    exit 2
else
    pgrep_status=$?
    if [[ $pgrep_status -ne 1 ]]; then
        echo "Could not check whether Horos is already running." >&2
        exit 2
    fi
fi

run_dir="$(mktemp -d "${TMPDIR:-/tmp}/horos-viewer-smoke.XXXXXX")"
app_pid=""
keep_logs=1
cleanup() {
    if [[ -n "$app_pid" ]]; then
        if kill -0 "$app_pid" 2>/dev/null; then kill "$app_pid" 2>/dev/null || true; fi
        wait "$app_pid" 2>/dev/null || true
    fi
    if [[ $keep_logs -eq 0 ]]; then
        rm -rf "$run_dir"
    else
        echo "Smoke test logs and temporary database: $run_dir" >&2
    fi
}
trap cleanup EXIT

python3 - "$app" "$script_dir/viewer-smoke.applescript.in" "$run_dir/viewer-smoke.applescript" <<'PY'
import json
import pathlib
import sys

app, source, output = sys.argv[1:]
text = pathlib.Path(source).read_text()
path_literal = json.dumps(str(pathlib.Path(app).resolve()), ensure_ascii=False)
pathlib.Path(output).write_text(text.replace("__APP_PATH_LITERAL__", path_literal))
PY
osacompile -o "$run_dir/viewer-smoke.scpt" "$run_dir/viewer-smoke.applescript"

for fixture in "${fixtures[@]}"; do
    fixture="$(cd "$(dirname "$fixture")" && pwd)/$(basename "$fixture")"
    name="$(basename "$fixture")"
    database_root="$run_dir/$name"
    mkdir -p "$database_root"
    echo "Testing $name"

    "$app/Contents/MacOS/Horos" \
        -DEFAULT_DATABASELOCATION 1 \
        -DEFAULT_DATABASELOCATIONURL "$database_root" \
        -DATABASELOCATION 1 \
        -DATABASELOCATIONURL "$database_root" \
        -moveToApplicationsFolderAlertSuppress YES \
        -COPYDATABASE NO \
        -CheckHorosUpdates NO \
        -STORESCP NO \
        -STORESCPTLS NO \
        -httpXMLRPCServer NO \
        -automaticWorkspaceLoad NO \
        >"$run_dir/$name.log" 2>&1 &
    app_pid=$!

    database_file="$database_root/Horos Data/Database.sql"
    for ((attempt=0; attempt<90; attempt++)); do
        if [[ -f "$database_file" ]]; then break; fi
        if ! kill -0 "$app_pid" 2>/dev/null; then
            echo "Horos exited during startup for $name" >&2
            exit 1
        fi
        sleep 1
    done
    if [[ ! -f "$database_file" ]]; then
        echo "Horos did not create the isolated database for $name" >&2
        exit 1
    fi

    # Database creation precedes AppKit and Apple Events registration.
    sleep 5
    if ! kill -0 "$app_pid" 2>/dev/null; then
        echo "Horos exited before the UI was ready for $name" >&2
        exit 1
    fi

    osascript "$run_dir/viewer-smoke.scpt" "$fixture"
    for ((attempt=0; attempt<20; attempt++)); do
        if ! kill -0 "$app_pid" 2>/dev/null; then break; fi
        sleep 1
    done
    if kill -0 "$app_pid" 2>/dev/null; then
        echo "Stopping the isolated Horos instance after $name"
        kill "$app_pid"
        wait "$app_pid" 2>/dev/null || true
    elif ! wait "$app_pid"; then
        echo "Horos exited abnormally after testing $name" >&2
        exit 1
    fi
    app_pid=""
done

keep_logs=0
echo "Viewer smoke test passed (${#fixtures[@]} fixture(s))."
