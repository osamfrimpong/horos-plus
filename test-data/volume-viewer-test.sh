#!/bin/bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
app="${HOROS_APP:-$repo_root/build/Build/Products/Release/Horos.app}"
with_pet=0
pacs_standin=0
pacs_tls_standin=0
for option in "$@"; do
    case "$option" in
        --with-pet) with_pet=1 ;;
        --pacs-standin) pacs_standin=1 ;;
        --pacs-tls-standin) pacs_standin=1; pacs_tls_standin=1 ;;
        *) echo "Usage: $0 [--with-pet | --pacs-standin | --pacs-tls-standin]" >&2; exit 2 ;;
    esac
done
if [[ $with_pet -eq 1 && $pacs_standin -eq 1 ]]; then
    echo "Use --with-pet or --pacs-standin in separate runs." >&2
    exit 2
fi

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
server_pid=""
keep_logs=1
cleanup() {
    if [[ -n "$app_pid" ]]; then
        if kill -0 "$app_pid" 2>/dev/null; then kill "$app_pid" 2>/dev/null || true; fi
        wait "$app_pid" 2>/dev/null || true
    fi
    if [[ -n "$server_pid" ]]; then
        if kill -0 "$server_pid" 2>/dev/null; then kill "$server_pid" 2>/dev/null || true; fi
        wait "$server_pid" 2>/dev/null || true
    fi
    if [[ $keep_logs -eq 0 ]]; then
        rm -rf "$run_dir"
    else
        echo "Volume test logs and temporary database: $run_dir" >&2
    fi
}
trap cleanup EXIT

if [[ $with_pet -eq 1 ]]; then
    python3 "$script_dir/generate-synthetic-volume.py" --with-pet "$run_dir/slices"
    expected_counts="60|2|1"
else
    python3 "$script_dir/generate-synthetic-volume.py" "$run_dir/slices"
    expected_counts="30|1|1"
fi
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
pacs_args=()
if [[ $pacs_standin -eq 1 ]]; then
    dcmtk_dir="$repo_root/build/Build/Intermediates.noindex/Horos.build/Release/DCMTK.build/CMake"
    store_scp="$dcmtk_dir/bin/storescp"
    echo_scu="$repo_root/build/Build/Products/Release/DCMTK/echoscu"
    dump_dcm="$repo_root/build/Build/Products/Release/DCMTK/dcmdump"
    pixels_dcm="$dcmtk_dir/bin/dcm2pnm"
    export DCMDICTPATH="$repo_root/build/Build/Products/Release/DCMTK/dicom.dic"
    if [[ ! -x "$store_scp" ]]; then
        cmake --build "$dcmtk_dir" --target storescp -j 4
    fi
    if [[ ! -x "$pixels_dcm" ]]; then
        cmake --build "$dcmtk_dir" --target dcm2pnm -j 4
    fi
    if [[ ! -x "$echo_scu" || ! -x "$dump_dcm" || ! -f "$DCMDICTPATH" ]]; then
        echo "Build the Release Horos scheme before the PACS stand-in test." >&2
        exit 2
    fi
    mkdir -p "$run_dir/received"
    port="$(python3 - <<'PY'
import socket
with socket.socket() as sock:
    sock.bind(("127.0.0.1", 0))
    print(sock.getsockname()[1])
PY
)"
    if [[ $pacs_tls_standin -eq 1 ]]; then
        openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
            -keyout "$run_dir/key.pem" -out "$run_dir/cert.pem" \
            -subj /CN=localhost >"$run_dir/openssl.log" 2>&1
        chmod 600 "$run_dir/key.pem"
        "$store_scp" -aet PACS_TEST +tls "$run_dir/key.pem" "$run_dir/cert.pem" \
            -pw -ic -od "$run_dir/received" "$port" >"$run_dir/PACS.log" 2>&1 &
    else
        "$store_scp" -aet PACS_TEST -od "$run_dir/received" "$port" >"$run_dir/PACS.log" 2>&1 &
    fi
    server_pid=$!
    pacs_ready=0
    for ((attempt=0; attempt<20; attempt++)); do
        if [[ $pacs_tls_standin -eq 1 ]]; then
            echo_args=(+tls "$run_dir/key.pem" "$run_dir/cert.pem" -pw +cf "$run_dir/cert.pem" -rc)
        else
            echo_args=()
        fi
        if "$echo_scu" -to 2 -aec PACS_TEST "${echo_args[@]}" 127.0.0.1 "$port" >"$run_dir/PACS-echo.log" 2>&1; then
            pacs_ready=1
            break
        fi
        if ! kill -0 "$server_pid" 2>/dev/null; then
            echo "PACS stand-in exited during startup." >&2
            exit 1
        fi
        sleep 1
    done
    if [[ $pacs_ready -ne 1 ]]; then
        echo "PACS stand-in did not answer C-ECHO." >&2
        exit 1
    fi
    if [[ $pacs_tls_standin -eq 1 ]]; then
        tls_node="TLSEnabled = 1; TLSAuthenticated = 0; TLSCertificateVerification = 0; TLSTrustedCertificateFile = $run_dir/cert.pem; TLSCipherSuites = ();"
    else
        tls_node=''
    fi
    node="({AETitle = PACS_TEST; Address = 127.0.0.1; Port = $port; Activated = 1; Send = 1; TransferSyntax = 0; retrieveMode = 0; $tls_node})"
    pacs_args=(-SERVERS "$node" -OSIRIXSERVERS '()' -syncDICOMNodes NO -searchDICOMBonjour NO)
fi
"$app/Contents/MacOS/Horos" \
    -DEFAULT_DATABASELOCATION 1 \
    -DEFAULT_DATABASELOCATIONURL "$database_root" \
    -DATABASELOCATION 1 \
    -DATABASELOCATIONURL "$database_root" \
    -moveToApplicationsFolderAlertSuppress YES \
    -COPYDATABASE NO \
    -CheckHorosUpdates NO \
    -MOUNT 2 \
    -STORESCP NO \
    -STORESCPTLS NO \
    "${pacs_args[@]}" \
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
    if [[ "$counts" == "$expected_counts" ]]; then break; fi
    if ! kill -0 "$app_pid" 2>/dev/null; then
        echo "Horos exited before the series finished importing." >&2
        exit 1
    fi
    sleep 1
done
if [[ "$counts" != "$expected_counts" ]]; then
    echo "Expected database counts $expected_counts (images|series|studies); found $counts." >&2
    exit 1
fi
if [[ $pacs_standin -eq 1 ]]; then
    echo "In the isolated Horos database, select a synthetic image or the Synthetic Horos study row."
    echo "Click Send (or Export to DICOM Network Node), choose PACS_TEST, and complete the send."
    if [[ $pacs_tls_standin -eq 1 ]]; then echo "PACS_TEST accepts only TLS connections in this run."; fi
elif [[ $with_pet -eq 1 ]]; then
    modality_counts="$(sqlite3 "$database_file" 'SELECT ZSERIES.ZMODALITY, COUNT(ZIMAGE.Z_PK) FROM ZSERIES JOIN ZIMAGE ON ZIMAGE.ZSERIES = ZSERIES.Z_PK GROUP BY ZSERIES.ZMODALITY ORDER BY ZSERIES.ZMODALITY;')"
    if [[ "$modality_counts" != $'CT|30\nPT|30' ]]; then
        echo "Expected CT and PT series with 30 images each; found $modality_counts." >&2
        exit 1
    fi
fi

echo "Synthetic series imported: $counts (images|series|studies)."
if [[ $with_pet -eq 1 ]]; then
    echo "In Horos, open the CT and PT series and check the PET/CT fusion viewer."
elif [[ $pacs_standin -eq 1 ]]; then
    echo "Wait for the DICOM send to finish before pressing Return."
else
    echo "In Horos, use the CT series to check the requested viewer workflows."
fi
echo "Press Return here after the manual check to verify the send, close the isolated app, and remove its database."
read -r _
if [[ $pacs_standin -eq 1 ]]; then
    received_files=()
    last_count=0
    stable_count=0
    for ((attempt=0; attempt<60; attempt++)); do
        received_files=("$run_dir"/received/*)
        count=${#received_files[@]}
        if [[ ! -f "${received_files[0]}" ]]; then count=0; fi
        if [[ $count -gt 0 && $count -eq $last_count ]]; then
            stable_count=$((stable_count + 1))
        else
            stable_count=0
        fi
        if [[ $stable_count -ge 5 ]]; then break; fi
        last_count=$count
        sleep 1
    done
    if [[ ! -f "${received_files[0]}" ]]; then
        echo "Expected at least one DICOM image from Horos; see $run_dir/PACS.log" >&2
        exit 1
    fi
    python3 - "$dump_dcm" "$pixels_dcm" "$run_dir/slices" "$run_dir/received" <<'PY'
from pathlib import Path
import re
import subprocess
import sys

dump, pixels, source_dir, received_dir = sys.argv[1:]
def instance_uid(path):
    output = subprocess.run([dump, "+P", "0008,0018", str(path)],
                            check=True, capture_output=True).stdout
    match = re.search(rb"\[([^]]+)\]", output)
    if not match:
        raise AssertionError(f"Missing SOP Instance UID in {path}")
    return match.group(1)

source = {instance_uid(path): path for path in Path(source_dir).glob("*.dcm")}
received_files = list(Path(received_dir).iterdir())
received = {instance_uid(path): path for path in received_files}
if len(source) != 30 or not received or len(received) != len(received_files) or not received.keys() <= source.keys():
    raise AssertionError("PACS stand-in received unexpected or duplicate SOP Instance UIDs")
for uid, path in received.items():
    expected = subprocess.run([pixels, "-M", "-W", "+opw", str(source[uid])],
                              check=True, capture_output=True).stdout
    actual = subprocess.run([pixels, "-M", "-W", "+opw", str(path)],
                            check=True, capture_output=True).stdout
    if expected != actual:
        raise AssertionError(f"Received DICOM pixels differ for SOP Instance UID {uid!r}")
print(f"Horos C-STORE client passed: {len(received)} synthetic CT image(s) and pixels matched.")
PY
fi
keep_logs=0
