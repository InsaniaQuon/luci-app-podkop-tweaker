#!/usr/bin/env python3
"""v2.0.0 | Sign the offline manifest, then prepare the immutable four-file release."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import stat
import subprocess
import tarfile
import tempfile

import build

REPO = "InsaniaQuon/luci-app-podkop-tweaker"
DOWNLOAD = f"https://github.com/{REPO}/releases/download"
PIN = build.ROOT / "release"
PUB = PIN / "usign.pub"
INDEX = "channel.json"
SIG = INDEX + ".sig"
MODULES = "migrator.json"
BRIDGE = "luci-app-podkop-tweaker-v4.17.0.tar.gz"
NAMES = (build.NAME, MODULES, INDEX, SIG)


def canonical(obj):
    return json.dumps(obj, ensure_ascii=True, separators=(",", ":"), sort_keys=True).encode() + b"\n"


def descriptor(name, version, raw, limit):
    if not 0 < len(raw) <= limit:
        raise ValueError(f"Invalid size for {name}")
    return dict(name=name, size=len(raw), sha256=hashlib.sha256(raw).hexdigest(),
                url=f"{DOWNLOAD}/v{version}/{name}")


def classic(path):
    match = re.fullmatch(r"luci-app-podkop-tweaker-v(4\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*))\.tar\.gz", path.name)
    if not match or path.is_symlink() or path.stat().st_size > 512000:
        raise ValueError("Invalid 4.x release")
    v = match[1]
    if int(v.split(".")[1]) < 16:
        raise ValueError("Unsupported migration source")
    with tarfile.open(path, "r:gz") as tar:
        ctrl = tar.extractfile("usr/lib/lua/luci/controller/podkop-tweaker.lua").read().decode()
        if re.findall(r'^local APP_VERSION = "([^"]+)"$', ctrl, re.M) != [v]:
            raise ValueError("4.x controller mismatch")
        if v == "4.17.0":
            bridge = tar.extractfile("usr/lib/lua/podkop-tweaker/bridge.lua").read().decode()
            if "api_bridge_status" not in ctrl or "api_upgrade_to_5" not in ctrl or "tools/upgrade.uc" not in bridge:
                raise ValueError("Missing bridge")
    return dict(version=v, **descriptor(path.name, v, path.read_bytes(), 512000))


def bundle(bridge, sources=()):
    if bridge.name != BRIDGE or bridge.stat().st_size > 256000:
        raise ValueError("Expected the Local-compatible 4.17.0 bridge")
    prior = {}
    for path in sources:
        item = classic(path)
        if item["version"] in ("4.16.0", "4.17.0") or item["version"] in prior or len(prior) >= 32:
            raise ValueError("Duplicate or unexpected source")
        prior[item["version"]] = item
    app = build.payload()
    build.verify(app)
    modules = {Path(p).name: raw.decode() for p, (raw, _) in build.inventory().items()
               if p.startswith("usr/share/ucode/pt/")}
    if (len(modules) > 128 or not all(re.fullmatch(r"[a-z][a-z0-9_]{0,48}\.uc", n) for n in modules)
            or PUB.read_text().replace("\n", "\\n") not in modules["channel.uc"]):
        raise ValueError("Unexpected module set or release key")
    migrator = canonical(modules)
    data = dict(format=1, channel="tweaker-5", bridge=classic(bridge), sources=prior,
                migrator=descriptor(MODULES, build.VERSION, migrator, 1 << 20),
                target=dict(version=build.VERSION, **descriptor(build.NAME, build.VERSION, app, build.LIMIT)))
    raw = canonical(data)
    if len(raw) > 65536:
        raise ValueError("Index exceeds receiver bound")
    return {build.NAME: app, MODULES: migrator, INDEX: raw}


def immutable(path, raw):
    if not path.exists():
        with path.open("xb") as file:
            file.write(raw)
    if path.is_symlink() or path.read_bytes() != raw:
        raise ValueError(f"Different bytes at {path}; retain the previous candidate")


def check_files(directory, expected):
    if set(p.name for p in directory.iterdir()) != set(NAMES):
        raise ValueError("Unexpected release inventory")
    for name in NAMES:
        path = directory / name
        if path.is_symlink() or not path.is_file() or path.read_bytes() != expected[name]:
            raise ValueError(f"Release mismatch: {name}")
    # Bind the complete artifact round-trip, not just the payload.
    return hashlib.sha256(canonical({n: hashlib.sha256(expected[n]).hexdigest() for n in NAMES})).hexdigest()


def check_secret(secret):
    if (secret.is_symlink() or not secret.is_file() or stat.S_IMODE(secret.stat().st_mode) != 0o600 or
            stat.S_IMODE(secret.parent.stat().st_mode) != 0o700 or secret.resolve().is_relative_to(build.ROOT)):
        raise ValueError("A private external signing key is required")


def manifest(scratch, usign, secret, prepare):
    message, _ = build.source()
    with tempfile.TemporaryDirectory(dir=scratch, prefix="manifest-") as tmp:
        path = Path(tmp) / build.INDEX
        path.write_bytes(message)
        signature = path.with_suffix(".json.sig") if prepare else build.SIGNATURE
        if prepare:
            subprocess.run([usign, "-S", "-s", secret, "-m", path, "-x", signature,
                            "-c", build.comment(message)], check=True)
        subprocess.run([usign, "-V", "-p", PUB, "-m", path, "-x", signature], check=True)
        if prepare:
            build.SIGNATURE.write_bytes(signature.read_bytes())
            build.inventory()
            print("Pinned public manifest signature:", build.comment(message))


def sign(directory, bridge, sources, usign, secret):
    expected = bundle(bridge, sources)
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    if any(p.name != build.NAME for p in directory.iterdir()):
        raise ValueError("Use a fresh candidate directory")
    for name, raw in expected.items():
        immutable(directory / name, raw)
    message = directory / INDEX
    signature = directory / SIG
    subprocess.run([usign, "-S", "-s", secret, "-m", message, "-x", signature], check=True)
    subprocess.run([usign, "-V", "-p", PUB, "-m", message, "-x", signature], check=True)
    expected[SIG] = signature.read_bytes()
    print("Signed release set:", check_files(directory, expected))


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("directory", nargs="?", type=Path)
    cli.add_argument("--prepare-manifest", action="store_true", help="Sign current sources and pin only the public signature")
    cli.add_argument("--scratch", required=True, type=Path)
    cli.add_argument("--bridge", type=Path)
    cli.add_argument("--source", action="append", type=Path, default=[])
    cli.add_argument("--usign", type=Path, required=True)
    cli.add_argument("--secret", type=Path, required=True)
    options = cli.parse_args()
    if options.prepare_manifest:
        if options.directory or options.bridge or options.source:
            cli.error("Prepare the manifest before selecting a release directory or bridge")
    elif not options.directory or not options.bridge:
        cli.error("Specify the release directory and --bridge")
    check_secret(options.secret)
    manifest(options.scratch, options.usign, options.secret, options.prepare_manifest)
    if not options.prepare_manifest:
        sign(options.directory, options.bridge, options.source, options.usign, options.secret)
