#!/usr/bin/env python3
"""v1.0.0 | Bind both CI artifact downloads to the verified set without rebuilding it."""
import argparse
import re
from pathlib import Path

import build
import channel


def digest(directory):
    files = {name: (directory / name).read_bytes() for name in channel.NAMES}
    for name in (channel.INDEX, channel.SIG):
        if files[name] != (channel.PIN / name).read_bytes():
            raise ValueError(f"Different signed metadata: {name}")
    return channel.check_files(directory, files)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("directory", nargs="?", type=Path)
    cli.add_argument("--expect")
    cli.add_argument("--tag", action="store_true")
    args = cli.parse_args()
    if args.tag:
        print("v" + build.VERSION)
    else:
        result = digest(args.directory)
        if args.expect is not None and (not re.fullmatch("[0-9a-f]{64}", args.expect) or result != args.expect):
            cli.error("Artifact inventory or bytes changed")
        print(result)
