#!/usr/bin/env python3
"""v1.2.0 | Release gate using a stock OpenWrt rootfs, no APK feed or local builder."""
import argparse
import gzip
import hashlib
import io
import json
from pathlib import Path
import re
import shutil
import subprocess as sp
import tarfile
import tempfile
import urllib.request

import build
import channel

ROOT = build.ROOT
IMAGE = "https://downloads.openwrt.org/releases/25.12.6/targets/x86/64/openwrt-25.12.6-x86-64-rootfs.tar.gz"
SHA = "55e52bb34de582a1ebe56bd50f94ff54ac7c77f5bca9cae807656d1930456da4"


def fetch(url, digest, cap):
    with urllib.request.urlopen(url, timeout=60) as stream:
        raw = stream.read(cap + 1)
    if len(raw) > cap or hashlib.sha256(raw).hexdigest() != digest:
        raise ValueError(f"Bad download: {url}")
    return raw


def image(directory):
    raw = fetch(IMAGE, SHA, 16 << 20)
    with tarfile.open(fileobj=io.BytesIO(raw)) as tar:
        for item in tar:
            path = item.name.removeprefix("./")
            if not (path.startswith(("lib/lib", "usr/lib/lib", "usr/lib/ucode/")) or path in (
                    "bin/busybox", "usr/bin/ucode", "usr/bin/usign", "usr/share/ucode/luci/http.uc")):
                continue
            if not item.isreg():
                continue
            tar.extract(item, directory, filter="data")
    for subdir in ["tmp", "work", "etc", "var", "proc", "dev"]:
        (directory / subdir).mkdir()
    for name, target in {"lib/ld-musl-x86_64.so.1": "libc.so", "usr/lib/libjson-c.so.5": "libjson-c.so.5.4.0",
                         "usr/lib/liblucihttp.so.0": "liblucihttp.so.0.1", "bin/sh": "busybox",
                         "usr/bin/sha256sum": "../../bin/busybox",
                         "bin/gzip": "busybox"}.items():
        (directory / name).symlink_to(target)
    shutil.copyfile(ROOT / "tools/ci_digest.uc", directory / "usr/share/ucode/digest.uc")
    # This stock profile also omits coreutils-timeout. Keep real execution
    # and a bounded child lifetime using ucode's native process primitive.
    timeout = directory / "bin/timeout"
    timeout.write_text("#!/usr/bin/ucode\nconst rc=system(slice(ARGV,1),int(ARGV[0])*1000);\n"
                       "exit(type(rc)=='int' && rc>=0 ? rc : 124);\n")
    timeout.chmod(0o755)


def baseline(path):
    pin = json.loads((ROOT / "tests/baseline.json").read_bytes())
    if path:
        raw = path.read_bytes()
        if hashlib.sha256(raw).hexdigest() != pin["sha256"]:
            raise ValueError("Invalid local baseline")
        return gzip.decompress(raw)
    # Retention can remove the tag and asset; this commit is an ancestor.
    # Derive a deterministic USTAR fixture from the same 54 files. The guest
    # also checks the independent, published immutable-file inventory digest.
    cmd = ["git", "-C", ROOT]
    names = sp.check_output([*cmd, "ls-tree", "-r", "--name-only", pin["commit"], "--", "etc", "usr", "www"],
                            text=True).splitlines()
    if len(names) != pin["files"]:
        raise ValueError("Incomplete 4.16.0 source")
    dst = io.BytesIO()
    with tarfile.open(fileobj=dst, mode="w", format=tarfile.USTAR_FORMAT) as tar:
        for name in names:
            data = sp.check_output([*cmd, "show", pin["commit"] + ":" + name])
            row = tarfile.TarInfo(name)
            row.size = len(data)
            row.mode = 0o755 if name.startswith(("etc/init.d/", "usr/bin/")) else 0o644
            tar.addfile(row, io.BytesIO(data))
    return dst.getvalue()


def exercise(work, guest):
    node, platform, version = sp.check_output(
        ["node", "-p", "[process.execPath,process.platform,process.versions.node].join('\\n')"], text=True).splitlines()
    if platform != "linux" or version != (ROOT / ".node-version").read_text().strip():
        raise RuntimeError("Linux Node pin mismatch")
    # Keep the caller's access to its 0700 scratch directory. Map that owner
    # to root only inside the guest for OpenWrt's UID/GID checks.
    sandbox = [
        "bwrap", "--unshare-all", "--unshare-user", "--uid", "0", "--gid", "0",
        "--die-with-parent", "--new-session", "--clearenv", "--ro-bind", guest.resolve(), "/",
        "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp", "--tmpfs", "/etc", "--dir", "/etc/config",
        "--tmpfs", "/var", "--dir", "/var/lock", "--ro-bind", work.resolve(), "/work", "--chdir", "/work"]
    uc = [*sandbox, "/usr/bin/ucode", "-L", "/work/usr/share/ucode"]
    for file in sorted(work.rglob("*")):
        if not file.is_file():
            continue
        if file.suffix == ".json":
            json.loads(file.read_bytes())
        if file.suffix == ".uc" or file.parent.name == "ucode" and file.suffix == "":
            sp.run([*uc, "-c", "-o", "/tmp/check", file.relative_to(work)], check=True, timeout=10)
        elif file.suffix in (".mjs", ".js"):
            sp.run([node, "--check", file], check=True, timeout=10)
        elif file.read_bytes().startswith(b"#!/bin/sh"):
            sp.run(["/bin/sh", "-n", file], check=True)
    tests = work / "tests"
    for spec in sorted(tests.glob("*_spec.uc")) + [tests / "commands.uc", tests / "signed.uc"]:
        sp.run([*uc, spec.relative_to(work)], check=True, timeout=100)
    for spec in sorted(tests.glob("*_spec.mjs")):
        sp.run([node, "--permission", "--allow-fs-read=tests", "--allow-fs-read=www", spec],
               env={}, cwd=work, check=True, timeout=35)


def gate(args, tmp):
    guest = tmp / "image"
    work = tmp / "work"
    work.mkdir()
    pin = args.candidate or channel.PIN
    index = (pin / channel.INDEX).read_bytes()
    meta = json.loads(index)
    bridge = args.bridge or work / channel.BRIDGE
    if not args.bridge:
        url = f"{channel.DOWNLOAD}/v4.17.0/{channel.BRIDGE}"
        bridge.write_bytes(fetch(url, meta["bridge"]["sha256"], 256000))
    else:
        shutil.copyfile(bridge, work / channel.BRIDGE)
    sources = []
    for version, item in meta["sources"].items():
        if not re.fullmatch(r"4\.[0-9]+\.[0-9]+", version):
            raise ValueError("Invalid prior source")
        name = f"luci-app-podkop-tweaker-v{version}.tar.gz"
        path = work / name
        channel.immutable(path, fetch(f"{channel.DOWNLOAD}/v{version}/{name}", item["sha256"], 512000))
        sources.append(path)
    expected = channel.bundle(bridge, sources)
    expected[channel.SIG] = (pin / channel.SIG).read_bytes()
    if expected[channel.INDEX] != index:
        raise ValueError("Signed release no longer matches source or bridge")
    if args.candidate:
        channel.check_files(args.candidate, expected)
    image(guest)
    for name, data in expected.items():
        (work / name).write_bytes(data)
    (work / "baseline.tar").write_bytes(baseline(args.baseline))
    (work / "payload.tar").write_bytes(gzip.decompress(expected[build.NAME]))
    with tarfile.open(work / build.NAME) as tar:
        tar.extractall(work, filter="data")
    shutil.copytree(ROOT / "tests", work / "tests")
    exercise(work, guest)
    args.output.mkdir(parents=True, exist_ok=True)
    for name, data in expected.items():
        channel.immutable(args.output / name, data)
    return channel.check_files(args.output, expected)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--scratch", type=Path, required=True)
    cli.add_argument("--output", type=Path, required=True)
    cli.add_argument("--tag", required=True)
    cli.add_argument("--candidate", type=Path)
    cli.add_argument("--baseline", type=Path)
    cli.add_argument("--bridge", type=Path)
    cli.add_argument("--github-output", type=Path)
    args = cli.parse_args()
    if args.tag != "v" + build.VERSION:
        cli.error("Tag/version disagreement")
    args.scratch.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=args.scratch) as tmp:
        result = gate(args, Path(tmp).resolve())
    print("Verified release set:", result)
    if args.github_output:
        with args.github_output.open("a", encoding="utf-8") as output:
            print(f"digest={result}", file=output)
