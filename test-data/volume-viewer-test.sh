#!/bin/bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
app="${HOROS_APP:-$repo_root/build/Build/Products/Release/Horos.app}"

if [[ ! -x "$app/Contents/MacOS/Horos" ]]; then
    echo "Missing built Horos app: $app" >&2
    exit 2
fi
for command in pgrep osascript python3 sqlite3; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "Missing command: $command" >&2
        exit 2
    fi
done
if pgrep -x Horos >/dev/null 2>&1; then
    echo "Quit the running Horos instance before starting the volume test." >&2
    exit 2
else
    pgrep_status=$?
    if [[ $pgrep_status -ne 1 ]]; then
        echo "Could not check whether Horos is already running." >&2
        exit 2
    fi
fi

run_dir="$(mktemp -d "${TMPDIR:-/tmp}/horos-volume-viewer.XXXXXX")"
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
        echo "Volume test logs and temporary database: $run_dir" >&2
    fi
}
trap cleanup EXIT

python3 "$script_dir/generate-synthetic-volume.py" "$run_dir/slices"
python3 - "$app" "$run_dir/import.applescript" <<'PY'
import json
from pathlib import Path
import sys

app, output = sys.argv[1:]
script = '''on run argv
    tell application APP_PATH
        with timeout of 180 seconds
            repeat with filePath in argv
                SelectImageFile from ((POSIX file (contents of filePath)) as text)
                delay 0.25
            end repeat
            delay 2
            OpenViewerForSelected
        end timeout
    end tell
end run
'''
Path(output).write_text(script.replace("APP_PATH", json.dumps(str(Path(app).resolve()))))
PY

database_root="$run_dir/database"
mkdir -p "$database_root"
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
    >"$run_dir/Horos.log" 2>&1 &
app_pid=$!

database_file="$database_root/Horos Data/Database.sql"
for ((attempt=0; attempt<90; attempt++)); do
    if [[ -f "$database_file" ]]; then break; fi
    if ! kill -0 "$app_pid" 2>/dev/null; then
        echo "Horos exited during startup." >&2
        exit 1
    fi
    sleep 1
done
if [[ ! -f "$database_file" ]]; then
    echo "Horos did not create the isolated database." >&2
    exit 1
fi
sleep 5

# Pass only explicit DICOM files. Passing the containing folder to
# SelectImageFile may cause Horos to scan outside the synthetic series.
slices=("$run_dir"/slices/*.dcm)
osascript "$run_dir/import.applescript" "${slices[@]}"

counts=""
for ((attempt=0; attempt<60; attempt++)); do
    counts="$(sqlite3 "$database_file" 'SELECT (SELECT COUNT(*) FROM ZIMAGE), (SELECT COUNT(*) FROM ZSERIES), (SELECT COUNT(*) FROM ZSTUDY);' 2>/dev/null || true)"
    if [[ "$counts" == "30|1|1" ]]; then break; fi
    if ! kill -0 "$app_pid" 2>/dev/null; then
        echo "Horos exited before the series finished importing." >&2
        exit 1
    fi
    sleep 1
done
if [[ "$counts" != "30|1|1" ]]; then
    echo "Expected 30 images, 1 series, 1 study; found $counts." >&2
    exit 1
fi

echo "Synthetic CT series imported: 30 images, 1 series, 1 study."
echo "In Horos, use the synthetic series to open MPR, Volume Rendering, and Endoscopy."
echo "Check that each view renders and closes without a crash."
echo "Press Return here after the manual check to close the isolated app and remove its database."
read -r _
keep_logs=0
