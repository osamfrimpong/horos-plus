#!/usr/bin/env python3
"""Check the synthetic DICOM pixels after independent DCMTK decoding."""

from __future__ import annotations

import hashlib
import json
import os
import re
import struct
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
DCMTK_BUILD = ROOT / "build/Build/Intermediates.noindex/Horos.build/Release/DCMTK.build/CMake"
CONVERTER = DCMTK_BUILD / "bin/dcm2pnm"
DICTIONARY = ROOT / "build/Build/Products/Release/DCMTK/dicom.dic"
DUMP = ROOT / "build/Build/Products/Release/DCMTK/dcmdump"
GDCM_BUILD = ROOT / "build/Build/Intermediates.noindex/Horos.build/Release/GDCM.build/CMake"
GDCM_CONVERTER = GDCM_BUILD / "bin/gdcmconv"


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

        pet = volume / "synthetic-pt-015.dcm"

        def tag_value(tag: str) -> str:
            output = subprocess.run([str(DUMP), "+P", tag, str(pet)], check=True,
                                    capture_output=True, env=env).stdout
            match = re.search(rb"\[([^]]+)\]", output)
            if match is None:
                raise AssertionError(f"Missing PET tag {tag}")
            return match.group(1).decode("ascii")

        if tag_value("0054,1001") != "BQML" or tag_value("0054,1102") != "NONE":
            raise AssertionError("Synthetic PET units or decay correction differ from the SUV reference")
        weight = float(tag_value("0010,1030"))
        dose = float(tag_value("0018,1074"))
        suv = 4500 * weight * 1000 / dose
        if abs(suv - manifest["pet_suv_reference"]["expected_suv_bw"]) > 1e-6:
            raise AssertionError(f"Unexpected synthetic PET SUV reference: {suv}")
        print(f"Synthetic PET hotspot SUV reference: {suv:.2f}.")

        samples = ROOT / "test-data/dicom-samples"
        plain = samples / "MR_small.dcm"
        rle = samples / "MR_small_RLE.dcm"
        j2k = samples / "MR_small_jp2klossless.dcm"
        if plain.is_file() and rle.is_file() and j2k.is_file():
            expected_files = dict(
                line.split(maxsplit=1)[::-1] for line in (samples / "SHA256SUMS").read_text().splitlines()
            )
            for source in (plain, rle, j2k):
                if hashlib.sha256(source.read_bytes()).hexdigest() != expected_files[source.name]:
                    raise AssertionError(f"Pinned DICOM checksum mismatch for {source.name}")
            if not GDCM_CONVERTER.is_file():
                subprocess.run(["cmake", "-S", str(ROOT / "GDCM"), "-B", str(GDCM_BUILD),
                                "-DGDCM_BUILD_APPLICATIONS=ON", "-DCMAKE_EXE_LINKER_FLAGS=-lc++"], check=True)
                subprocess.run(["cmake", "--build", str(GDCM_BUILD), "--target", "gdcmconv", "-j", "4"], check=True)
            decompressed = Path(temporary) / "mr-j2k-uncompressed.dcm"
            subprocess.run([str(GDCM_CONVERTER), "--raw", "-i", str(j2k), "-o", str(decompressed)],
                           check=True, capture_output=True)
            decoded = []
            for source in (plain, rle, decompressed):
                decoded.append(subprocess.run([str(CONVERTER), "-M", "-W", "+opw", str(source)],
                                          check=True, capture_output=True, env=env).stdout)
            if decoded[0] != decoded[1] or decoded[0] != decoded[2]:
                raise AssertionError("RLE/JPEG 2000 MR pixels differ from the uncompressed reference")
            print("Pinned MR RLE and JPEG 2000 pixels matched the uncompressed MR reference.")


if __name__ == "__main__":
    main()
