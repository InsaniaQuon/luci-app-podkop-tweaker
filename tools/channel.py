#!/usr/bin/env python3
"""v3.0.0 | Sign the offline manifest, then prepare the immutable native release."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import stat
import subprocess
import tempfile

import build

REPO = "InsaniaQuon/luci-app-podkop-tweaker"
DOWNLOAD = f"https://github.com/{REPO}/releases/download"
PIN = build.ROOT / "release"
PUB = PIN / "usign.pub"
INDEX = "channel.json"
SIG = INDEX + ".sig"
MODULES = "migrator.json"
NAMES = (build.NAME, MODULES, INDEX, SIG)
# The 5.2.0 Git receiver validates this descriptor and sources before using
# target. It never downloads the bridge asset.
COMPAT = dict(version="4.17.0", name="luci-app-podkop-tweaker-v4.17.0.tar.gz", size=224485,
              url=f"{DOWNLOAD}/v4.17.0/luci-app-podkop-tweaker-v4.17.0.tar.gz",
              sha256="53ef6668b3f67c453c6cf4d74f2e8eeacce1fe1c433bc65e639f3491843d91bd")


def canonical(obj):
    return json.dumps(obj, ensure_ascii=True, separators=(",", ":"), sort_keys=True).encode() + b"\n"


def descriptor(name, version, raw, limit):
    if not 0 < len(raw) <= limit:
        raise ValueError(f"Invalid size for {name}")
    return dict(name=name, size=len(raw), sha256=hashlib.sha256(raw).hexdigest(),
                url=f"{DOWNLOAD}/v{version}/{name}")


def bundle():
    app = build.payload()
    build.verify(app)
    modules = {Path(p).name: raw.decode() for p, (raw, _) in build.inventory().items()
               if p.startswith("usr/share/ucode/pt/")}
    key = PUB.read_text().replace("\n", "\\n")
    if (len(modules) > 128 or not all(re.fullmatch(r"[a-z][a-z0-9_]{0,48}\.uc", n) for n in modules)
            or key not in modules["channel.uc"] or not {"bootstrap.uc", "fresh.uc"} <= modules.keys()):
        raise ValueError("Unexpected module set or release key")
    for name in ("legacy.uc", "migrate.uc"):
        if not re.fullmatch(r"// [^\r\n]+\n?", modules[name]):
            raise ValueError(f"Expected a reserved filename only: {name}")
    loader = (build.ROOT / "tools/upgrade.uc").read_bytes()
    url = f"https://raw.githubusercontent.com/{REPO}/v{build.VERSION}/tools/upgrade.uc"
    commands = re.findall(r"^\(umask 077; .*\)$", (build.ROOT / "README.md").read_text(), re.M)
    if (len(loader) > 32768 or key.encode() not in loader or len(commands) != 1
            or url not in commands[0] or hashlib.sha256(loader).hexdigest() not in commands[0]):
        raise ValueError("Check the Terminal command, version, launcher hash and release key")
    migrator = canonical(modules)
    data = dict(format=1, channel="tweaker-5", bridge=COMPAT, sources={},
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


def sign(directory, usign, secret):
    expected = bundle()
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
    cli.add_argument("--usign", type=Path, required=True)
    cli.add_argument("--secret", type=Path, required=True)
    options = cli.parse_args()
    if options.prepare_manifest:
        if options.directory:
            cli.error("Prepare the manifest before selecting a release directory")
    elif not options.directory:
        cli.error("Specify the release directory")
    check_secret(options.secret)
    manifest(options.scratch, options.usign, options.secret, options.prepare_manifest)
    if not options.prepare_manifest:
        sign(options.directory, options.usign, options.secret)
