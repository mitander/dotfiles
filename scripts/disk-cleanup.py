#!/usr/bin/env python3
"""Report disk pressure and stale development outputs. Never remove scanned files."""

import argparse
import json
import os
import shutil
import stat
import subprocess
import sys
import time
from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path
from tempfile import NamedTemporaryFile

DAY = 86400
GB = 1_000_000_000


@dataclass(frozen=True)
class Area:
    path: Path
    days: int | None = None
    group: str = "Evidence"


def project_areas(root: Path, warnings: list[str]) -> Iterator[Area]:
    if not root.is_dir() or root.is_symlink():
        return
    device = root.stat().st_dev

    def failed(error: OSError) -> None:
        warnings.append(str(error))

    for directory, children, files in os.walk(root, onerror=failed):
        project = Path(directory)
        try:
            same_device = project.stat().st_dev == device
        except OSError as error:
            failed(error)
            same_device = False
        if not same_device:
            children.clear()
            continue
        for name in children.copy():
            child = project / name
            if name in {".git", ".build", ".tmp", "node_modules", ".venv", "vendor"}:
                children.remove(name)
            elif name.endswith("-evidence") or name.startswith("checkpoint-"):
                children.remove(name)
                yield Area(child)
            elif name == "target":
                children.remove(name)
                if "Cargo.toml" not in files or not (child / ".rustc_info.json").is_file():
                    continue
                # Entire target directories can also contain scripts and retained test evidence.
                for profile in ("debug", "release"):
                    output = child / profile
                    if (output / ".cargo-lock").is_file():
                        yield Area(output / "incremental", 14, "Cargo")
                        yield Area(output / "build", 30, "Cargo")
                        yield Area(output / "deps", 30, "Cargo")
            elif name in {".zig-cache", "zig-cache"}:
                children.remove(name)
                if "build.zig" in files:
                    yield Area(child, 30, "Zig")


def areas(home: Path, warnings: list[str]) -> Iterator[Area]:
    yield from project_areas(home / "c", warnings)
    for relative, group in (
        ("c/p/kuna/.build", "Kuna .build"),
        (".local/state/kuna-retained", "Kuna retained"),
    ):
        parent = home / relative
        if parent.is_dir() and parent.resolve() == parent:
            try:
                for path in parent.iterdir():
                    yield Area(path, group=group)
            except OSError as error:
                warnings.append(str(error))
    for relative in (
        ".pi/agent/sessions",
        ".pi/agent/ayu/checkpoints",
        "Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw",
        ".cache/uv",
        ".npm/_cacache",
        ".cargo/registry/cache",
        ".rustup/tmp",
        "Library/Caches/com.spotify.client",
        "Library/Application Support/Spotify/PersistentCache/Storage",
        "Pictures/Screenshots",
    ):
        yield Area(home / relative, group=f"~/{relative}")
    for pattern in ("myran-check.*/final-target", "myran-match.*/target"):
        for path in Path("/private/tmp").glob(pattern):
            if path.parent.stat().st_uid == os.getuid():
                yield Area(path, group="Myran temporary builds")


def measure(path: Path, device: int, seen: set[int]) -> tuple[int, float]:
    pending = [path]
    size = 0
    newest = 0.0
    while pending:
        current = pending.pop()
        info = current.lstat()
        if info.st_dev != device or stat.S_ISLNK(info.st_mode):
            continue
        newest = max(newest, info.st_mtime)
        if stat.S_ISDIR(info.st_mode):
            pending.extend(current.iterdir())
        elif stat.S_ISREG(info.st_mode):
            if info.st_nlink > 1:
                if info.st_ino in seen:
                    continue
                seen.add(info.st_ino)
            size += info.st_blocks * 512
    return size, newest


def report(home: Path, *, details: bool) -> tuple[str, dict[str, int] | None]:
    now = time.time()
    device = home.stat().st_dev
    seen: set[int] = set()
    rows: list[tuple[int, str]] = []
    stale = 0
    older_experiments = 0
    sizes: dict[str, int] = {}
    warnings: list[str] = []
    for area in areas(home, warnings):
        path = area.path
        try:
            # Path.exists() can hide permission errors and make data look removed.
            if path.resolve(strict=True) != path:
                continue
        except FileNotFoundError:
            continue
        except OSError as error:
            warnings.append(str(error))
            continue
        try:
            size, newest = measure(path, device, seen)
        except OSError as error:
            warnings.append(str(error))
            continue
        if not size:
            continue
        # Active sessions may change after the scan starts.
        age = max(0, int((now - newest) // DAY))
        sizes[area.group] = sizes.get(area.group, 0) + size
        if area.group == "Kuna .build" and age >= 30:
            older_experiments += size
            label = "review 30d+"
        elif area.days is None:
            label = "review"
        elif age >= area.days:
            label = f"stale ({area.days}d)"
            stale += size
        else:
            label = "recent"
        if details or size >= 100_000_000:
            name = f"~/{path.relative_to(home)}" if path.is_relative_to(home) else str(path)
            rows.append((size, f"{size / GB:7.3f} GB  {age:4}d  {label:12}  {name}"))

    lines = [
        f"Stale build outputs: {stale / GB:.2f} GB allocated, not guaranteed reclaimable.",
        f"Kuna .build: {sizes.get('Kuna .build', 0) / GB:.2f} GB, including "
        f"{older_experiments / GB:.2f} GB unchanged for 30+ days (review only).",
        "Age uses latest modification, not last use. No activity or deletion checks.",
    ]
    if warnings:
        lines.append(f"Partial scan: {len(warnings)} errors. First: {warnings[0]}")
    if not details:
        lines.append("Showing areas >= 100 MB. Use dry-run for all sizes.")
    lines.extend(line for _, line in sorted(rows, reverse=True))
    return "\n".join(lines), None if warnings else sizes


def comparison(previous: dict[str, int], current: dict[str, int]) -> str:
    since = time.strftime("%Y-%m-%d %H:%M", time.localtime(previous["time"]))
    free_change = current["free"] - previous["free"]
    lines = [f"Since {since}: free space {free_change / GB:+.3f} GB."]
    groups = (current.keys() | previous.keys()) - {"time", "free"}
    changes = {key: current.get(key, 0) - previous.get(key, 0) for key in groups}
    for key in sorted(changes, key=lambda k: (-abs(changes[k]), k)):
        if abs(changes[key]) >= 1_000_000:
            lines.append(f"  {changes[key] / GB:+.3f} GB  {key}")
    if groups:
        lines.append("Tracked changes >= 1 MB only. Other disk use is not measured.")
    return "\n".join(lines) + "\n"


def write_latest(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(dir=path.parent, mode="w", encoding="utf-8", delete=False) as output:
        output.write(text)
    Path(output.name).replace(path)


def history(path: Path, current: dict[str, int], *, save: bool, limit: int) -> str:
    try:
        records = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        records = []
    if not isinstance(records, list) or not all(
        isinstance(row, dict)
        and {"time", "free"} <= row.keys()
        and all(type(v) is int and v >= 0 for v in row.values())
        for row in records
    ):
        raise ValueError(f"Invalid disk history: {path}")
    delta = comparison(records[-1], current) if records else "No previous snapshot.\n"
    if save:
        records.append(current)
        write_latest(path, json.dumps(records[-limit:], indent=2) + "\n")
    return delta


def status(free: int) -> str:
    level = "URGENT" if free < 40 * GB else "LOW" if free < 75 * GB else "OK"
    return f"{level}: {free / GB:.1f} GB free"


def main() -> None:
    parser = argparse.ArgumentParser(
        description=__doc__,
        epilog="Compare against the last saved snapshot. ~/Library/Logs/disk-cleanup/ holds "
        "30 status snapshots and 12 grouped reports. Dry-run shows all sizes without saving.",
    )
    parser.add_argument("command", choices=("report", "dry-run", "status"))
    parser.add_argument("--scheduled", action="store_true", help="save latest report on macOS")
    parser.add_argument("--save", action="store_true", help="record a snapshot and print it")
    args = parser.parse_args()
    save = args.scheduled or args.save
    if args.command == "dry-run" and save:
        parser.error("dry-run never saves snapshots")
    home = Path.home().resolve()
    free = shutil.disk_usage(home).free
    message = status(free)
    text = f"{time.strftime('%Y-%m-%d %H:%M')}  {message}  (report only)\n"
    directory = home / "Library/Logs/disk-cleanup"
    daily = args.command == "status"
    kind = "status" if daily else "report"
    timestamp = int(time.time())
    body, sizes = ("", {}) if daily else report(home, details=args.command == "dry-run")
    if sizes is not None:
        text += history(
            directory / f"{kind}.json",
            {"time": timestamp, "free": free, **sizes},
            save=save,
            limit=30 if daily else 12,
        )
    else:
        text += "Partial scan: comparison skipped and baseline unchanged.\n"
    text += body + "\n"
    if save:
        write_latest(directory / f"{kind}.txt", text)
    if not args.scheduled:
        print(text, end="")
    elif daily and free < 75 * GB and sys.platform == "darwin":
        subprocess.run(
            [
                "/usr/bin/osascript",
                "-e",
                f'display notification "{message}" with title "Disk space"',
            ],
            check=True,
            timeout=10,
        )


if __name__ == "__main__":
    main()
