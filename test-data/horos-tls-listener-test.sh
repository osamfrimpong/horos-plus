#!/bin/bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
app="${HOROS_APP:-$repo_root/build/Build/Products/Release/Horos.app}"
dcmtk_dir="$repo_root/build/Build/Intermediates.noindex/Horos.build/Release/DCMTK.build/CMake"
echo_scu="$repo_root/build/Build/Products/Release/DCMTK/echoscu"
store_scu="$dcmtk_dir/bin/storescu"
dump_dcm="$repo_root/build/Build/Products/Release/DCMTK/dcmdump"
export DCMDICTPATH="$repo_root/build/Build/Products/Release/DCMTK/dicom.dic"

if [[ ! -x "$app/Contents/MacOS/Horos" || ! -x "$echo_scu" || ! -x "$dump_dcm" || ! -f "$DCMDICTPATH" ]]; then
    echo "Build the Release Horos scheme before the Horos TLS listener test." >&2
    exit 2
fi
if [[ ! -x "$store_scu" ]]; then
    cmake --build "$dcmtk_dir" --target storescu -j 4
fi

run_dir="$(mktemp -d "${TMPDIR:-/tmp}/horos-tls-listener.XXXXXX")"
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
        echo "Horos TLS listener logs and isolated database: $run_dir" >&2
    fi
}
trap cleanup EXIT

python3 "$script_dir/generate-synthetic-volume.py" "$run_dir/slices"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
    -keyout "$run_dir/key.pem" -out "$run_dir/cert.pem" \
    -subj /CN=localhost >"$run_dir/openssl.log" 2>&1
openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
    -keyout "$run_dir/other-key.pem" -out "$run_dir/other-cert.pem" \
    -subj /CN=untrusted >"$run_dir/openssl-other.log" 2>&1
chmod 600 "$run_dir/key.pem" "$run_dir/other-key.pem"

port="$(python3 - <<'PY'
import socket
with socket.socket() as sock:
    sock.bind(("127.0.0.1", 0))
    print(sock.getsockname()[1])
PY
)"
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
    -MOUNT 2 \
    -STORESCP NO \
    -STORESCPTLS YES \
    -TLSStoreSCPAETITLE HOROS_TLS_TEST \
    -TLSStoreSCPAEPORT "$port" \
    -TLSStoreSCPPrivateKeyFile "$run_dir/key.pem" \
    -TLSStoreSCPCertificateFile "$run_dir/cert.pem" \
    -TLSStoreSCPTrustedCertificateFile "$run_dir/cert.pem" \
    -TLSStoreSCPCertificateVerification 0 \
    -TLSStoreSCPCipherSuites '()' \
    -hideListenerError YES \
    -publishDICOMBonjour NO \
    -httpXMLRPCServer NO \
    -automaticWorkspaceLoad NO \
    >"$run_dir/Horos.log" 2>&1 &
app_pid=$!

database_file="$database_root/Horos Data/Database.sql"
for ((attempt=0; attempt<90; attempt++)); do
    if [[ -f "$database_file" ]]; then break; fi
    if ! kill -0 "$app_pid" 2>/dev/null; then
        echo "Horos exited during TLS startup; see $run_dir/Horos.log" >&2
        exit 1
    fi
    sleep 1
done
if [[ ! -f "$database_file" ]]; then
    echo "Horos did not create the isolated database." >&2
    exit 1
fi

echo_ok=0
for ((attempt=0; attempt<60; attempt++)); do
    if "$echo_scu" -d -to 2 -aec HOROS_TLS_TEST \
        +tls "$run_dir/key.pem" "$run_dir/cert.pem" -pw \
        +cf "$run_dir/cert.pem" -rc 127.0.0.1 "$port" \
        >"$run_dir/echo.log" 2>&1; then
        echo_ok=1
        break
    fi
    if ! kill -0 "$app_pid" 2>/dev/null; then
        echo "Horos exited before TLS C-ECHO; see $run_dir/Horos.log" >&2
        exit 1
    fi
    sleep 1
done
if [[ $echo_ok -ne 1 ]] || ! rg -q 'Transport connection: TLS over TCP/IP' "$run_dir/echo.log"; then
    echo "Horos TLS C-ECHO failed; see $run_dir/echo.log and $run_dir/Horos.log" >&2
    exit 1
fi

"$store_scu" -to 5 -aec HOROS_TLS_TEST \
    +tls "$run_dir/key.pem" "$run_dir/cert.pem" -pw \
    +cf "$run_dir/cert.pem" -rc 127.0.0.1 "$port" \
    "$run_dir/slices/synthetic-ct-015.dcm" >"$run_dir/store.log" 2>&1
counts=""
for ((attempt=0; attempt<60; attempt++)); do
    counts="$(sqlite3 "$database_file" 'SELECT (SELECT COUNT(*) FROM ZIMAGE), (SELECT COUNT(*) FROM ZSERIES), (SELECT COUNT(*) FROM ZSTUDY);' 2>/dev/null || true)"
    if [[ "$counts" == "1|1|1" ]]; then break; fi
    sleep 1
done
if [[ "$counts" != "1|1|1" ]]; then
    echo "Horos TLS C-STORE did not import one image; found $counts. See $run_dir/Horos.log" >&2
    exit 1
fi

if "$echo_scu" -to 2 -aec HOROS_TLS_TEST \
    +tls "$run_dir/other-key.pem" "$run_dir/other-cert.pem" -pw \
    +cf "$run_dir/cert.pem" -rc 127.0.0.1 "$port" \
    >"$run_dir/untrusted.log" 2>&1; then
    echo "Horos TLS listener accepted an untrusted client certificate." >&2
    exit 1
fi
if "$echo_scu" -to 2 -aec HOROS_TLS_TEST 127.0.0.1 "$port" \
    >"$run_dir/plaintext.log" 2>&1; then
    echo "Horos TLS listener accepted a plaintext DICOM client." >&2
    exit 1
fi
if ! kill -0 "$app_pid" 2>/dev/null || ! "$echo_scu" -to 2 -aec HOROS_TLS_TEST \
    +tls "$run_dir/key.pem" "$run_dir/cert.pem" -pw \
    +cf "$run_dir/cert.pem" -rc 127.0.0.1 "$port" \
    >"$run_dir/echo-after-negatives.log" 2>&1; then
    echo "Horos TLS listener stopped answering trusted clients after the rejection checks." >&2
    exit 1
fi

protocol="$(rg -m 1 'Protocol    :' "$run_dir/echo.log" | sed 's/.*Protocol    : //')"
cipher="$(rg -m 1 'Ciphersuite :' "$run_dir/echo.log" | sed 's/.*Ciphersuite : //')"
if [[ "$protocol" != TLSv1.2 && "$protocol" != TLSv1.3 ]]; then
    echo "Horos negotiated an obsolete TLS protocol: $protocol" >&2
    exit 1
fi
echo "Horos TLS listener passed: $protocol, $cipher; C-ECHO/C-STORE succeeded, untrusted and plaintext clients rejected."
keep_logs=0
