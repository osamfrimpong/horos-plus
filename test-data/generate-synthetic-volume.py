#!/usr/bin/env python3
"""Generate a deterministic, synthetic 30-slice CT volume for viewer checks."""

from __future__ import annotations

import argparse
import hashlib
import json
import struct
import uuid
from array import array
from pathlib import Path
from sys import byteorder


CT_IMAGE_STORAGE = "1.2.840.10008.5.1.4.1.1.2"
PET_IMAGE_STORAGE = "1.2.840.10008.5.1.4.1.1.128"
EXPLICIT_VR_LITTLE_ENDIAN = "1.2.840.10008.1.2.1"
UID_NAMESPACE = uuid.UUID("512fb3c0-e2f5-42ba-aa68-369459a29fb5")
LONG_VRS = {"OB", "OD", "OF", "OL", "OV", "OW", "SQ", "UC", "UN", "UR", "UT"}


def uid(name: str) -> str:
    return f"2.25.{uuid.uuid5(UID_NAMESPACE, name).int}"


def element(group: int, number: int, vr: str, value: bytes) -> bytes:
    if len(value) % 2:
        value += b"\0" if vr in {"UI", "OB", "OW"} else b" "
    tag = struct.pack("<HH", group, number) + vr.encode("ascii")
    if vr in LONG_VRS:
        return tag + b"\0\0" + struct.pack("<I", len(value)) + value
    if len(value) > 0xFFFF:
        raise ValueError(f"{vr} value is too long")
    return tag + struct.pack("<H", len(value)) + value


def text(group: int, number: int, vr: str, value: str) -> bytes:
    return element(group, number, vr, value.encode("ascii"))


def number(group: int, number_: int, vr: str, value: int) -> bytes:
    return element(group, number_, vr, struct.pack("<H" if vr == "US" else "<I", value))


def pixels_for_slice(index: int, size: int = 128, modality: str = "CT") -> bytes:
    z = index - 14.5
    pixels = array("h")
    for y in range(size):
        for x in range(size):
            distance_squared = (x - 63.5) ** 2 + (y - 63.5) ** 2 + (z * 2) ** 2
            if modality == "PT":
                hotspot = (x - 68) ** 2 + (y - 60) ** 2 + (z * 2) ** 2
                pixels.append(4500 if hotspot < 18 ** 2 else 0)
            else:
                pixels.append(1800 if distance_squared < 32 ** 2 else 0)
    if byteorder != "little":
        pixels.byteswap()
    return pixels.tobytes()


def pet_radiopharmaceutical_sequence() -> bytes:
    item_body = b"".join(
        [
            text(0x0018, 0x1072, "TM", "120000"),
            text(0x0018, 0x1074, "DS", "140000000"),
            text(0x0018, 0x1075, "DS", "6586"),
        ]
    )
    item = struct.pack("<HHI", 0xFFFE, 0xE000, len(item_body)) + item_body
    return element(0x0054, 0x0016, "SQ", item)


def slice_bytes(index: int, modality: str = "CT") -> tuple[bytes, str]:
    sop_class = PET_IMAGE_STORAGE if modality == "PT" else CT_IMAGE_STORAGE
    sop_uid = uid(f"image-{modality}-{index}" if modality == "PT" else f"image-{index}")
    meta_body = b"".join(
        [
            element(0x0002, 0x0001, "OB", b"\0\1"),
            text(0x0002, 0x0002, "UI", sop_class),
            text(0x0002, 0x0003, "UI", sop_uid),
            text(0x0002, 0x0010, "UI", EXPLICIT_VR_LITTLE_ENDIAN),
            text(0x0002, 0x0012, "UI", uid("implementation")),
            text(0x0002, 0x0013, "SH", "HOROSPLUS1"),
        ]
    )
    meta = number(0x0002, 0x0000, "UL", len(meta_body)) + meta_body
    z = index - 14.5
    pixel_data = pixels_for_slice(index, modality=modality)
    dataset = b"".join(
        [
            text(0x0008, 0x0008, "CS", "ORIGINAL\\PRIMARY\\AXIAL"),
            text(0x0008, 0x0016, "UI", sop_class),
            text(0x0008, 0x0018, "UI", sop_uid),
            text(0x0008, 0x0020, "DA", "20261203"),
            text(0x0008, 0x0021, "DA", "20261203"),
            text(0x0008, 0x0023, "DA", "20261203"),
            text(0x0008, 0x0030, "TM", "120000"),
            text(0x0008, 0x0031, "TM", "120000"),
            text(0x0008, 0x0033, "TM", "120000"),
            text(0x0008, 0x0060, "CS", modality),
            text(0x0008, 0x0070, "LO", "Horos synthetic test"),
            text(0x0010, 0x0010, "PN", "Synthetic^Horos"),
            text(0x0010, 0x0020, "LO", "HOROS-TEST"),
            *([text(0x0010, 0x1030, "DS", "70")] if modality == "PT" else []),
            text(0x0018, 0x0050, "DS", "1"),
            text(0x0020, 0x000D, "UI", uid("study")),
            text(0x0020, 0x000E, "UI", uid("series-PT" if modality == "PT" else "series")),
            text(0x0020, 0x0011, "IS", "2" if modality == "PT" else "1"),
            text(0x0020, 0x0013, "IS", str(index + 1)),
            text(0x0020, 0x0032, "DS", f"0\\0\\{z:g}"),
            text(0x0020, 0x0037, "DS", "1\\0\\0\\0\\1\\0"),
            text(0x0020, 0x0052, "UI", uid("frame-of-reference")),
            text(0x0020, 0x1041, "DS", f"{z:g}"),
            number(0x0028, 0x0002, "US", 1),
            text(0x0028, 0x0004, "CS", "MONOCHROME2"),
            number(0x0028, 0x0010, "US", 128),
            number(0x0028, 0x0011, "US", 128),
            text(0x0028, 0x0030, "DS", "1\\1"),
            number(0x0028, 0x0100, "US", 16),
            number(0x0028, 0x0101, "US", 16),
            number(0x0028, 0x0102, "US", 15),
            number(0x0028, 0x0103, "US", 1),
            text(0x0028, 0x1050, "DS", "2250" if modality == "PT" else "-100"),
            text(0x0028, 0x1051, "DS", "4500" if modality == "PT" else "2000"),
            text(0x0028, 0x1052, "DS", "0" if modality == "PT" else "-1024"),
            text(0x0028, 0x1053, "DS", "1"),
            *([pet_radiopharmaceutical_sequence(),
               text(0x0054, 0x1001, "CS", "BQML"),
               text(0x0054, 0x1102, "CS", "NONE")] if modality == "PT" else []),
            element(0x7FE0, 0x0010, "OW", pixel_data),
        ]
    )
    return b"\0" * 128 + b"DICM" + meta + dataset, hashlib.sha256(pixel_data).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--with-pet", action="store_true", help="also generate a spatially aligned PET series")
    parser.add_argument("output_directory", type=Path)
    args = parser.parse_args()
    output = args.output_directory
    output.mkdir(parents=True, exist_ok=True)
    if any(output.iterdir()):
        parser.error("output directory must be empty")

    modalities = ("CT", "PT") if args.with_pet else ("CT",)
    manifest = {"kind": "synthetic CT/PET volume" if args.with_pet else "synthetic CT volume",
                "slices": 30 * len(modalities), "rows": 128, "columns": 128, "pixel_sha256": {}}
    if args.with_pet:
        manifest["pet_suv_reference"] = {"weight_kg": 70, "dose_bq": 140000000,
                                         "hotspot_bq_per_ml": 4500, "expected_suv_bw": 2.25}
    for modality in modalities:
        for index in range(30):
            content, pixel_hash = slice_bytes(index, modality)
            name = f"synthetic-{modality.lower()}-{index + 1:03d}.dcm"
            (output / name).write_bytes(content)
            manifest["pixel_sha256"][name] = pixel_hash
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(f"Generated {manifest['slices']} synthetic {'CT/PET' if args.with_pet else 'CT'} slices in {output}")


if __name__ == "__main__":
    main()
