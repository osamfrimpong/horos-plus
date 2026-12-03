#!/bin/bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
dcmtk_dir="$repo_root/build/Build/Intermediates.noindex/Horos.build/Release/DCMTK.build/CMake"
echo_scu="$repo_root/build/Build/Products/Release/DCMTK/echoscu"
dump_dcm="$repo_root/build/Build/Products/Release/DCMTK/dcmdump"
store_scu="$dcmtk_dir/bin/storescu"
store_scp="$dcmtk_dir/bin/storescp"
export DCMDICTPATH="$repo_root/build/Build/Products/Release/DCMTK/dicom.dic"

for command in openssl python3; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "Missing command: $command" >&2
        exit 2
    fi
done
if [[ ! -x "$echo_scu" || ! -x "$dump_dcm" || ! -f "$DCMDICTPATH" ]]; then
    echo "Build the Release Horos scheme before the TLS loopback test." >&2
    exit 2
fi
if [[ ! -x "$store_scu" || ! -x "$store_scp" ]]; then
    cmake --build "$dcmtk_dir" --target storescu storescp -j 4
fi

run_dir="$(mktemp -d "${TMPDIR:-/tmp}/horos-dicom-tls.XXXXXX")"
server_pid=""
keep_logs=1
cleanup() {
    if [[ -n "$server_pid" ]]; then
        if kill -0 "$server_pid" 2>/dev/null; then kill "$server_pid" 2>/dev/null || true; fi
        wait "$server_pid" 2>/dev/null || true
    fi
    if [[ $keep_logs -eq 0 ]]; then
        rm -rf "$run_dir"
    else
        echo "TLS loopback logs: $run_dir" >&2
    fi
}
trap cleanup EXIT

mkdir -p "$run_dir/received"
python3 "$script_dir/generate-synthetic-volume.py" "$run_dir/slices"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
    -keyout "$run_dir/key.pem" -out "$run_dir/cert.pem" \
    -subj /CN=localhost >"$run_dir/openssl.log" 2>&1
openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
    -keyout "$run_dir/other-key.pem" -out "$run_dir/other-cert.pem" \
    -subj /CN=untrusted >"$run_dir/openssl-other.log" 2>&1

port="$(python3 - <<'PY'
import socket
with socket.socket() as sock:
    sock.bind(("127.0.0.1", 0))
    print(sock.getsockname()[1])
PY
)"
"$store_scp" -aet PACS_TLS +tls "$run_dir/key.pem" "$run_dir/cert.pem" \
    -pw -ic -od "$run_dir/received" "$port" >"$run_dir/server.log" 2>&1 &
server_pid=$!

echo_ok=0
for ((attempt=0; attempt<20; attempt++)); do
    if "$echo_scu" -d -to 2 -aec PACS_TLS \
        +tls "$run_dir/key.pem" "$run_dir/cert.pem" -pw \
        +cf "$run_dir/cert.pem" -rc 127.0.0.1 "$port" \
        >"$run_dir/echo.log" 2>&1; then
        echo_ok=1
        break
    fi
    if ! kill -0 "$server_pid" 2>/dev/null; then
        echo "TLS stand-in exited during startup." >&2
        exit 1
    fi
    sleep 1
done
if [[ $echo_ok -ne 1 ]] || ! rg -q 'Transport connection: TLS over TCP/IP' "$run_dir/echo.log" || \
        ! rg -q 'Received Echo Response \(Success\)' "$run_dir/echo.log"; then
    echo "Authenticated TLS C-ECHO failed; see $run_dir/echo.log" >&2
    exit 1
fi

"$store_scu" -to 5 -aec PACS_TLS \
    +tls "$run_dir/key.pem" "$run_dir/cert.pem" -pw \
    +cf "$run_dir/cert.pem" -rc 127.0.0.1 "$port" \
    "$run_dir/slices/synthetic-ct-015.dcm" >"$run_dir/store.log" 2>&1
received_files=("$run_dir"/received/*)
if [[ ${#received_files[@]} -ne 1 || ! -f "${received_files[0]}" ]]; then
    echo "Encrypted C-STORE did not deliver one image; see $run_dir/store.log" >&2
    exit 1
fi
source_uid="$("$dump_dcm" +P 0008,0018 "$run_dir/slices/synthetic-ct-015.dcm")"
received_uid="$("$dump_dcm" +P 0008,0018 "${received_files[0]}")"
if [[ "$source_uid" != "$received_uid" ]]; then
    echo "Encrypted C-STORE changed the SOP instance UID." >&2
    exit 1
fi

if "$echo_scu" -to 2 -aec PACS_TLS \
    +tls "$run_dir/key.pem" "$run_dir/cert.pem" -pw \
    +cf "$run_dir/other-cert.pem" -rc 127.0.0.1 "$port" \
    >"$run_dir/untrusted.log" 2>&1; then
    echo "Untrusted TLS certificate was unexpectedly accepted." >&2
    exit 1
fi
if "$echo_scu" -to 2 -aec PACS_TLS 127.0.0.1 "$port" \
    >"$run_dir/plaintext.log" 2>&1; then
    echo "Plaintext DICOM was unexpectedly accepted on the TLS port." >&2
    exit 1
fi

protocol="$(rg -m 1 'Protocol    :' "$run_dir/echo.log" | sed 's/.*Protocol    : //')"
cipher="$(rg -m 1 'Ciphersuite :' "$run_dir/echo.log" | sed 's/.*Ciphersuite : //')"
echo "DICOM TLS loopback passed: $protocol, $cipher; C-ECHO/C-STORE succeeded, untrusted and plaintext clients rejected."
keep_logs=0
