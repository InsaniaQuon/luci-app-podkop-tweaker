#!/usr/bin/env python3
"""v3.0.0 | Verify a native release in stock OpenWrt and report checks to GitHub Actions."""
import argparse
from contextlib import ExitStack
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
import time
import urllib.request

import build
import channel

ROOT = build.ROOT
IMAGE = "https://downloads.openwrt.org/releases/25.12.6/targets/x86/64/openwrt-25.12.6-x86-64-rootfs.tar.gz"
SHA = "55e52bb34de582a1ebe56bd50f94ff54ac7c77f5bca9cae807656d1930456da4"

SYNTAX = "Syntax & Structure"
SUITES = {
    "Backend — ucode": "*_spec.uc",
    "Command Execution": "commands.uc",
    "Signatures & Integrity": "signed.uc",
    "Frontend — JavaScript": "*_spec.mjs",
}
ARTIFACT = "Release Artifact"


def duration(seconds):
    if seconds < 0.001:
        return "<1 ms"
    return f"{seconds * 1000:.0f} ms" if seconds < 1 else f"{seconds:.2f} s"


class Stage:
    """Track actual exits, including the first failed file. Unreached stages stay skipped."""

    def __init__(self, name, actions):
        self.name = name
        self.actions = actions
        self.result = "⏭️ Skipped"
        self.elapsed = "—"
        self.detail = ""
        self.current = ""

    def __enter__(self):
        if self.actions:
            print(f"::group::{self.name}", flush=True)
        self.start = time.monotonic()
        return self

    def __exit__(self, kind, error, traceback):
        self.elapsed = duration(time.monotonic() - self.start)
        self.result = "❌ Failed" if kind else "✅ Passed"
        if not self.actions:
            return
        print("::endgroup::", flush=True)
        if kind:
            # Only repository paths can be attached to a source annotation.
            item = re.sub(r"[^a-zA-Z0-9 ./_-]", "?", self.current)[:180]
            source = ""
            if item == self.current and item.startswith(("tests/", "tools/", "etc/", "usr/", "www/")):
                source = f"file={item},"
            reason = kind.__name__
            if isinstance(error, sp.CalledProcessError):
                reason = f"exit {error.returncode}"
            elif isinstance(error, sp.TimeoutExpired):
                reason = f"timeout after {error.timeout} s"
            failure = f"{item} ({reason})" if item else reason
            print(f"::error {source}title={self.name}::{failure}", flush=True)
            self.detail = "; ".join(filter(None, (self.detail, f"`{failure}`")))
        print(f"{self.result} · {self.name} · {self.detail} · {self.elapsed}", flush=True)


def summary(path, stages, elapsed):
    with path.open("a", encoding="utf-8") as out:
        print(f"### Native checks · {build.VERSION}-{build.REVISION} · {duration(elapsed)}\n", file=out)
        print("| Stage | Result | Details | Time |\n|---|---|---|---:|", file=out)
        for stage in stages.values():
            print(f"| {stage.name} | {stage.result} | {stage.detail or '—'} | {stage.elapsed} |", file=out)
        print(file=out)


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


def syntax(work, guest, stage):
    stage.current = "Linux Node.js pin"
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
    checked = 0
    for file in sorted(work.rglob("*")):
        if not file.is_file():
            continue
        stage.current = "tools/upgrade.uc" if file == work / "upgrade.uc" else file.relative_to(work).as_posix()
        if file.suffix == ".json":
            json.loads(file.read_bytes())
        elif file.suffix == ".uc" or file.parent.name == "ucode" and file.suffix == "":
            sp.run([*uc, "-c", "-o", "/tmp/check", file.relative_to(work)], check=True, timeout=10)
        elif file.suffix in (".mjs", ".js"):
            sp.run([node, "--check", file], check=True, timeout=10)
        elif file.read_bytes().startswith(b"#!/bin/sh"):
            sp.run(["/bin/sh", "-n", file], check=True)
        else:
            continue
        checked += 1
    stage.detail = f"{checked} files"
    return uc, node


def exercise(work, uc, node, stages):
    for name, pattern in SUITES.items():
        with stages[name] as stage:
            stage.current = "Test discovery"
            specs = sorted((work / "tests").glob(pattern))
            if not specs:
                raise RuntimeError(f"No tests matched {pattern}")
            total = len(specs)
            stage.detail = f"0/{total} passed"
            for number, spec in enumerate(specs, 1):
                stage.current = spec.relative_to(work).as_posix()
                if stage.actions:
                    print(f"[{number}/{total}] {stage.current!r}", flush=True)
                if spec.suffix == ".uc":
                    sp.run([*uc, spec.relative_to(work)], check=True, timeout=100)
                else:
                    sp.run([node, "--permission", "--allow-fs-read=tests", "--allow-fs-read=www", spec],
                           env={}, cwd=work, check=True, timeout=35)
                stage.detail = f"{number}/{total} passed"
            stage.detail = f"{total}/{total} suites" if "*" in pattern else f"`{pattern}`"


def prepare(args, work, guest, stage):
    stage.current = "Release inputs and launcher"
    work.mkdir()
    pin = args.candidate or channel.PIN
    index = (pin / channel.INDEX).read_bytes()
    expected = channel.bundle()
    expected[channel.SIG] = (pin / channel.SIG).read_bytes()
    if expected[channel.INDEX] != index:
        raise ValueError("Signed release no longer matches source")
    if args.candidate:
        channel.check_files(args.candidate, expected)
    stage.current = "OpenWrt image"
    image(guest)
    stage.current = "Test workspace"
    for name, data in expected.items():
        (work / name).write_bytes(data)
    shutil.copyfile(ROOT / "tools/upgrade.uc", work / "upgrade.uc")
    (work / "payload.tar").write_bytes(gzip.decompress(expected[build.NAME]))
    with tarfile.open(work / build.NAME) as tar:
        tar.extractall(work, filter="data")
    shutil.copytree(ROOT / "tests", work / "tests")
    return expected


def gate(args, stages, cli):
    with ExitStack() as scratch:
        with stages[SYNTAX] as stage:
            if args.tag != "v" + build.VERSION:
                stage.current = "Tag/version disagreement"
                cli.error(stage.current)
            stage.current = "Scratch directory"
            args.scratch.mkdir(parents=True, exist_ok=True)
            tmp = Path(scratch.enter_context(tempfile.TemporaryDirectory(dir=args.scratch))).resolve()
            work, guest = tmp / "work", tmp / "image"
            expected = prepare(args, work, guest, stage)
            uc, node = syntax(work, guest, stage)
        exercise(work, uc, node, stages)

    with stages[ARTIFACT] as stage:
        stage.current = "Release directory"
        args.output.mkdir(parents=True, exist_ok=True)
        for name, data in expected.items():
            stage.current = name
            channel.immutable(args.output / name, data)
        stage.current = "Release inventory"
        result = channel.check_files(args.output, expected)
        print("Verified release set:", result)
        if args.github_output:
            stage.current = "GitHub digest output"
            with args.github_output.open("a", encoding="utf-8") as output:
                print(f"digest={result}", file=output)
        stage.detail = f"{len(expected)} files verified"


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--scratch", type=Path, required=True)
    cli.add_argument("--output", type=Path, required=True)
    cli.add_argument("--tag", required=True)
    cli.add_argument("--candidate", type=Path)
    cli.add_argument("--github-output", type=Path)
    cli.add_argument("--github-summary", type=Path, help="Group Actions logs and append a Markdown test summary")
    args = cli.parse_args()
    stages = {name: Stage(name, bool(args.github_summary)) for name in (SYNTAX, *SUITES, ARTIFACT)}
    started = time.monotonic()
    try:
        gate(args, stages, cli)
    except (sp.CalledProcessError, sp.TimeoutExpired):
        if not args.github_summary:
            raise
        # The grouped test output and annotation already identify the failed command.
        raise SystemExit(1) from None
    finally:
        if args.github_summary:
            summary(args.github_summary, stages, time.monotonic() - started)
