import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/disk-cleanup.py"


class DiskCleanup(unittest.TestCase):
    def setUp(self) -> None:
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name).resolve()

    def command(self, *args: str) -> str:
        return subprocess.check_output(
            [sys.executable, str(SCRIPT), *args],
            env={**os.environ, "HOME": str(self.home)},
            cwd=self.home,
            stderr=subprocess.STDOUT,
            text=True,
        )

    def test_age_uses_newest_descendant_and_only_known_outputs_are_candidates(self) -> None:
        project = self.home / "c/p/worktrees/example"
        target = project / "target"
        profile = target / "debug"
        old = time.time() - 20 * 86400
        for name in ("incremental", "deps", "build", "evidence"):
            folder = profile / name
            folder.mkdir(parents=True)
            item = folder / "data"
            item.write_bytes(b"keep")
            if name != "build":
                os.utime(item, (old, old))
            os.utime(folder, (old, old))
        (project / "Cargo.toml").touch()
        (target / ".rustc_info.json").touch()
        (profile / ".cargo-lock").touch()
        (project / "build.zig").touch()
        (project / ".zig-cache").symlink_to(profile / "evidence")

        before = list(self.home.rglob("*"))
        text = self.command("dry-run")
        self.assertRegex(text, r"20d +stale \(14d\) +.*/incremental")
        self.assertRegex(text, r"20d +recent +.*/deps")
        self.assertRegex(text, r"0d +recent +.*/build")
        self.assertNotIn("evidence", text)
        self.assertNotIn(".zig-cache", text)
        self.assertCountEqual(before, self.home.rglob("*"))
        self.assertEqual((profile / "incremental/data").read_bytes(), b"keep")

    def test_retained_runs_stay_review_only(self) -> None:
        run = self.home / "c/p/kuna/.build/trial"
        run.mkdir(parents=True)
        (run / "result").write_bytes(b"keep")
        self.assertRegex(self.command("dry-run"), r"review +~/c/p/kuna/.build/trial")
        old = time.time() - 31 * 86400
        for path in (run, run / "result"):
            os.utime(path, (old, old))
        self.assertRegex(self.command("dry-run"), r"review 30d\+ +~/c/p/kuna/.build/trial")
        self.assertEqual((run / "result").read_bytes(), b"keep")

    def test_checkpoint_builds_are_review_only(self) -> None:
        project = self.home / "c/p/worktrees/myran-rex-evidence/checkpoint-1"
        cache = project / ".zig-cache"
        cache.mkdir(parents=True)
        (project / "build.zig").touch()
        (cache / "object").write_bytes(b"keep")
        future = time.time() + 60
        os.utime(cache, (future, future))
        text = self.command("dry-run")
        self.assertRegex(text, r"0d +review +~/c/p/worktrees/myran-rex-evidence")
        self.assertNotIn(".zig-cache", text)

    def test_scheduled_report_replaces_previous_report(self) -> None:
        log = self.home / "Library/Logs/disk-cleanup/report.txt"
        self.command("report", "--scheduled")
        log.write_text("previous")
        self.command("report", "--scheduled")
        self.assertIn("report only", log.read_text())
        self.assertIn("Since ", log.read_text())
        self.assertEqual(len(json.loads(log.with_suffix(".json").read_text())), 2)

    def test_growth_uses_saved_baseline_not_last_preview(self) -> None:
        self.command("report", "--save")
        folder = self.home / "c/p/kuna/.build/new-run"
        folder.mkdir(parents=True)
        item = folder / "data"
        item.write_bytes(os.urandom(2_000_000))
        for command in ("report", "dry-run"):
            self.assertIn("+0.002 GB  Kuna .build", self.command(command))
        self.command("report", "--save")
        item.unlink()
        self.assertIn("-0.002 GB  Kuna .build", self.command("report"))

    def test_history_is_bounded_and_status_does_not_replace_report(self) -> None:
        directory = self.home / "Library/Logs/disk-cleanup"
        directory.mkdir(parents=True)
        for kind, limit in (("status", 30), ("report", 12)):
            path = directory / f"{kind}.json"
            path.write_text(json.dumps([{"time": i, "free": 1} for i in range(limit)]))
            self.command(kind, "--save")
            rows = json.loads(path.read_text())
            self.assertEqual(len(rows), limit)
            self.assertEqual(rows[0]["time"], 1)
            self.assertGreater(rows[-1]["time"], limit)
        self.assertEqual(len(json.loads((directory / "status.json").read_text())), 30)

    def test_partial_report_keeps_baseline(self) -> None:
        if os.getuid() == 0:
            self.skipTest("root can read locked directories")
        self.command("report", "--save")
        snapshot = self.home / "Library/Logs/disk-cleanup/report.json"
        before = snapshot.read_bytes()
        locked = self.home / "c/locked"
        locked.mkdir(parents=True)
        locked.chmod(0)
        try:
            self.assertIn("baseline unchanged", self.command("report", "--save"))
        finally:
            locked.chmod(0o700)
        self.assertEqual(snapshot.read_bytes(), before)

    def test_clean_is_not_a_command(self) -> None:
        with self.assertRaises(subprocess.CalledProcessError) as error:
            self.command("clean")
        self.assertEqual(error.exception.returncode, 2)


if __name__ == "__main__":
    unittest.main()
