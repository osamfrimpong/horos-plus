#!/usr/bin/env python3
"""Check the synthetic DICOM pixels after independent DCMTK decoding."""

from __future__ import annotations

import hashlib
import json
import os
import struct
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
DCMTK_BUILD = ROOT / "build/Build/Intermediates.noindex/Horos.build/Release/DCMTK.build/CMake"
CONVERTER = DCMTK_BUILD / "bin/dcm2pnm"
DICTIONARY = ROOT / "build/Build/Products/Release/DCMTK/dicom.dic"


def main() -> None:
    if not CONVERTER.is_file():
        subprocess.run(["cmake", "--build", str(DCMTK_BUILD), "--target", "dcm2pnm", "-j", "4"], check=True)
    if not DICTIONARY.is_file():
        raise SystemExit("Build the Release Horos scheme before the pixel check.")
    env = dict(os.environ, DCMDICTPATH=str(DICTIONARY))

    with tempfile.TemporaryDirectory(prefix="horos-pixel-accuracy-") as temporary:
        volume = Path(temporary) / "volume"
        subprocess.run(["python3", str(ROOT / "test-data/generate-synthetic-volume.py"),
                        "--with-pet", str(volume)], check=True, stdout=subprocess.DEVNULL)
        manifest = json.loads((volume / "manifest.json").read_text())
        for name, expected_hash in manifest["pixel_sha256"].items():
            output = subprocess.run([str(CONVERTER), "-M", "-W", "+opw", str(volume / name)],
                                    check=True, capture_output=True, env=env).stdout
            fields = output.split()
            if fields[:4] != [b"P2", b"128", b"128", b"65535"]:
                raise AssertionError(f"Unexpected PGM header for {name}: {fields[:4]}")
            values = [int(field) - 32768 for field in fields[4:]]
            if len(values) != 128 * 128:
                raise AssertionError(f"Unexpected decoded pixel count for {name}")
            decoded = struct.pack("<" + "h" * len(values), *values)
            if hashlib.sha256(decoded).hexdigest() != expected_hash:
                raise AssertionError(f"Decoded pixel hash mismatch for {name}")
            if name == "synthetic-ct-015.dcm":
                assert values[0] == 0
                assert values[64 * 128 + 64] == 1800
                assert values[64 * 128 + 96] == 0
            elif name == "synthetic-pt-015.dcm":
                assert values[0] == 0
                assert values[60 * 128 + 68] == 4500
                assert values[64 * 128 + 96] == 0
        print(f"DCMTK pixel decoding matched all {manifest['slices']} synthetic CT/PET slices.")


if __name__ == "__main__":
    main()
