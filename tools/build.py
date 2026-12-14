#!/usr/bin/env python3
"""Reproduce the single-file signed USTAR payload for the native receiver (v2.0.0)."""
import argparse
import base64
import gzip
import hashlib
import io
import json
from pathlib import Path
import re
import tarfile

ROOT = Path(__file__).resolve().parents[1]
IDENTITY = ROOT / "usr/share/ucode/pt/version.uc"
VERSION, REVISION = re.fullmatch(
    r"'use strict';\nreturn \{ version: '(5\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*))', revision: ([1-9]\d*) \};\n?",
    IDENTITY.read_text(encoding="utf-8")).groups()
NAME = f"luci-app-podkop-tweaker-v{VERSION}.tar.gz"
INDEX = "manifest.json"
SIGNATURE = ROOT / "release" / (INDEX + ".sig")
LIMIT = 2 << 20


def source():
    files = {}
    rows = []
    for folder in ("etc", "usr", "www"):
        for path in sorted((ROOT / folder).rglob("*")):
            if path.is_symlink() or not (path.is_dir() or path.is_file()):
                raise ValueError(f"Unsupported member {path}")
            if path.is_dir():
                continue
            name = path.relative_to(ROOT).as_posix()
            if not re.fullmatch(r"[a-zA-Z0-9._/-]{1,100}", name) or name.endswith((".lua", ".htm")):
                raise ValueError(name)
            raw = path.read_bytes()
            if not 0 < len(raw) <= LIMIT or b"\r" in raw or b"\0" in raw:
                raise ValueError(f"Invalid source bytes: {name}")
            raw.decode("utf-8")
            mode = 0o755 if name.startswith(("etc/init.d/", "usr/bin/", "etc/hotplug.d/")) else 0o644
            kind = "default" if name.startswith("etc/config/") else "code"
            files[name] = (raw, mode)
            rows.append(dict(path=name, size=len(raw), mode=mode, kind=kind,
                             sha256=hashlib.sha256(raw).hexdigest()))
    meta = dict(format=1, version=VERSION, revision=int(REVISION), files=rows)
    # Format 1: compact ASCII JSON, fields and entries in the order above,
    # one final LF. Sign these exact bytes before appending the last field.
    message = json.dumps(meta, separators=(",", ":"), ensure_ascii=True).encode() + b"\n"
    return message, files


def comment(message):
    # Detect a stale public pin during a source build. Only usign authenticates it.
    return "SHA256:" + hashlib.sha256(message).hexdigest()


def inventory():
    message, files = source()
    header, encoded, end = SIGNATURE.read_bytes().split(b"\n")
    if end or header != b"untrusted comment: " + comment(message).encode():
        raise ValueError("Source changed; sign the manifest with channel.py --prepare-manifest")
    signature = base64.b64decode(encoded, validate=True)
    if len(signature) != 74 or not signature.startswith(b"Ed") or base64.b64encode(signature) != encoded:
        raise ValueError("Invalid usign manifest signature")
    index = message[:-2] + b',"signature":"' + encoded + b'"}\n'
    if len(index) > 131072 or len(files) >= 512 or sum(len(raw) for raw, _ in files.values()) + len(index) > 8 << 20:
        raise ValueError("Exceeded receiver limits")
    return {INDEX: (index, 0o644), **files}


def payload():
    dst = io.BytesIO()
    with tarfile.open(fileobj=dst, mode="w", format=tarfile.USTAR_FORMAT) as tar:
        for name, (raw, mode) in inventory().items():
            member = tarfile.TarInfo(name)
            member.size, member.mode = len(raw), mode
            tar.addfile(member, io.BytesIO(raw))
    return gzip.compress(dst.getvalue(), compresslevel=9, mtime=0)


def verify(data):
    if not 0 < len(data) <= LIMIT:
        raise ValueError("Invalid archive length")
    expected = inventory()
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as tar:
        if tar.getnames() != list(expected):
            raise ValueError("Archive inventory differs from source")
        for entry in tar:
            raw, mode = expected[entry.name]
            if (not entry.isreg() or entry.mode != mode or entry.size != len(raw)
                    or tar.extractfile(entry).read() != raw):
                raise ValueError(f"Parity failure: {entry.name}")
    print(f"{VERSION}-{REVISION}: {len(expected)-1} files, {len(data)} bytes, SHA256 {hashlib.sha256(data).hexdigest()}")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("directory", type=Path)
    cli.add_argument("--verify", action="store_true")
    cli.add_argument("--tag", default=f"v{VERSION}")
    args = cli.parse_args()
    if args.tag != f"v{VERSION}":
        cli.error("Tag/version mismatch")
    output = args.directory / NAME
    if not args.verify:
        data = payload()
        verify(data)
        output.parent.mkdir(exist_ok=True, parents=True)
        if output.exists() and output.read_bytes() != data:
            cli.error("Retain previous bytes and choose a new output directory")
        if not output.exists():
            with output.open("xb") as f:
                f.write(data)
    verify(output.read_bytes())
