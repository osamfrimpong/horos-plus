#!/bin/bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
app="${HOROS_APP:-$repo_root/build/Build/Products/Release/Horos.app}"
dcmtk_dir="$repo_root/build/Build/Intermediates.noindex/Horos.build/Release/DCMTK.build/CMake"
echo_scu="$repo_root/build/Build/Products/Release/DCMTK/echoscu"
store_scu="$dcmtk_dir/bin/storescu"
find_scu="$dcmtk_dir/bin/findscu"
move_scu="$dcmtk_dir/bin/movescu"
dump_dcm="$repo_root/build/Build/Products/Release/DCMTK/dcmdump"
export DCMDICTPATH="$repo_root/build/Build/Products/Release/DCMTK/dicom.dic"

if [[ ! -x "$app/Contents/MacOS/Horos" || ! -x "$echo_scu" || ! -x "$dump_dcm" || ! -f "$DCMDICTPATH" ]]; then
    echo "Build the Release Horos scheme before the loopback test." >&2
    exit 2
fi
if [[ ! -x "$store_scu" ]]; then
    cmake --build "$dcmtk_dir" --target storescu -j 4
fi
if [[ ! -x "$find_scu" ]]; then
    cmake --build "$dcmtk_dir" --target findscu -j 4
fi
if [[ ! -x "$move_scu" ]]; then
    cmake --build "$dcmtk_dir" --target movescu -j 4
fi
for command in pgrep python3 sqlite3; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "Missing command: $command" >&2
        exit 2
    fi
done
if pgrep -x Horos >/dev/null 2>&1; then
    echo "Quit the running Horos instance before starting the loopback test." >&2
    exit 2
else
    pgrep_status=$?
    if [[ $pgrep_status -ne 1 ]]; then
        echo "Could not check whether Horos is already running." >&2
        exit 2
    fi
fi

run_dir="$(mktemp -d "${TMPDIR:-/tmp}/horos-dicom-loopback.XXXXXX")"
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
        echo "Loopback logs and temporary database: $run_dir" >&2
    fi
}
trap cleanup EXIT

python3 "$script_dir/generate-synthetic-volume.py" "$run_dir/slices"
port="$(python3 - <<'PY'
import socket
with socket.socket() as sock:
    sock.bind(("127.0.0.1", 0))
    print(sock.getsockname()[1])
PY
)"
move_port="$(python3 - <<'PY'
import socket
with socket.socket() as sock:
    sock.bind(("127.0.0.1", 0))
    print(sock.getsockname()[1])
PY
)"
if [[ "$move_port" == "$port" ]]; then
    echo "Temporary DICOM ports collided; retry the test." >&2
    exit 1
fi
move_destination="({AETitle = MOVE_DEST; Address = 127.0.0.1; Port = $move_port; Activated = 1; TransferSyntax = 0; retrieveMode = 0;})"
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
    -AEPORT "$port" \
    -AETITLE HOROS_TEST \
    -STORESCP YES \
    -STORESCPTLS NO \
    -SERVERS "$move_destination" \
    -OSIRIXSERVERS '()' \
    -syncDICOMNodes NO \
    -searchDICOMBonjour NO \
    -publishDICOMBonjour NO \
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

echo "Waiting for Horos DICOM listener on port $port"
echo_ok=0
for ((attempt=0; attempt<60; attempt++)); do
    if "$echo_scu" -to 2 -aec HOROS_TEST 127.0.0.1 "$port" >"$run_dir/echo.log" 2>&1; then
        echo_ok=1
        break
    fi
    if ! kill -0 "$app_pid" 2>/dev/null; then
        echo "Horos exited before the DICOM listener started." >&2
        exit 1
    fi
    sleep 1
done
if [[ $echo_ok -ne 1 ]]; then
    echo "C-ECHO did not succeed; see $run_dir/echo.log" >&2
    exit 1
fi

"$store_scu" -to 5 -aec HOROS_TEST 127.0.0.1 "$port" \
    "$run_dir/slices/synthetic-ct-015.dcm" >"$run_dir/store.log" 2>&1

counts=""
for ((attempt=0; attempt<60; attempt++)); do
    counts="$(sqlite3 "$database_file" 'SELECT (SELECT COUNT(*) FROM ZIMAGE), (SELECT COUNT(*) FROM ZSERIES), (SELECT COUNT(*) FROM ZSTUDY);' 2>/dev/null || true)"
    if [[ "$counts" == "1|1|1" ]]; then break; fi
    if ! kill -0 "$app_pid" 2>/dev/null; then
        echo "Horos exited before C-STORE import completed." >&2
        exit 1
    fi
    sleep 1
done
if [[ "$counts" != "1|1|1" ]]; then
    echo "C-STORE returned but expected 1 image, 1 series, 1 study; found $counts." >&2
    exit 1
fi

mkdir -p "$run_dir/responses"
"$find_scu" -S -to 5 -td 10 -aec HOROS_TEST -X -od "$run_dir/responses" \
    -k 0008,0052=STUDY -k 0010,0020=HOROS-TEST -k 0020,000D= \
    127.0.0.1 "$port" >"$run_dir/find.log" 2>&1
query_matched=0
for response in "$run_dir"/responses/rsp*.dcm; do
    if [[ -f "$response" ]]; then
        patient_id="$("$dump_dcm" +P 0010,0020 "$response")"
        if [[ "$patient_id" == *HOROS-TEST* ]]; then
            query_matched=1
            break
        fi
    fi
done
if [[ $query_matched -ne 1 ]]; then
    echo "C-FIND did not return the synthetic study; see $run_dir/find.log" >&2
    exit 1
fi

fixture="$run_dir/slices/synthetic-ct-015.dcm"
study_line="$("$dump_dcm" +P 0020,000d "$fixture")"
instance_line="$("$dump_dcm" +P 0008,0018 "$fixture")"
if [[ ! "$study_line" =~ \[([^]]+)\] ]]; then
    echo "Could not read the synthetic study UID." >&2
    exit 1
fi
study_uid="${BASH_REMATCH[1]}"
if [[ ! "$instance_line" =~ \[([^]]+)\] ]]; then
    echo "Could not read the synthetic instance UID." >&2
    exit 1
fi
instance_uid="${BASH_REMATCH[1]}"
mkdir -p "$run_dir/received"
"$move_scu" -S -to 5 -td 20 -aec HOROS_TEST -aem MOVE_DEST \
    +P "$move_port" -od "$run_dir/received" \
    -k 0008,0052=STUDY -k 0020,000D="$study_uid" \
    127.0.0.1 "$port" >"$run_dir/move.log" 2>&1
received_files=("$run_dir"/received/*)
if [[ ${#received_files[@]} -ne 1 || ! -f "${received_files[0]}" ]]; then
    echo "C-MOVE did not return exactly one file; see $run_dir/move.log" >&2
    exit 1
fi
returned_line="$("$dump_dcm" +P 0008,0018 "${received_files[0]}")"
if [[ "$returned_line" != *"[$instance_uid]"* ]]; then
    echo "C-MOVE returned a different DICOM instance; see $run_dir/move.log" >&2
    exit 1
fi

echo "DICOM loopback passed: C-ECHO, C-STORE, C-FIND, and C-MOVE for 1 image."
keep_logs=0
