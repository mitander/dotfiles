"""Exercise tree and tokei together without depending on terminal layout."""

import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/loc-tree.py"


class LocTreeTests(unittest.TestCase):
    def test_literal_root_and_batched_counts(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary) / "source dir;$(touch BAD)"
            root.mkdir()
            (root / "page.html").write_text(
                "<html>\n<script>\n// comment\nconst x = 1;\n</script>\n</html>\n",
                encoding="utf-8",
            )
            for index in range(130):
                (root / f"batch {index}.py").write_text("# comment\nx = 1\n", encoding="utf-8")

            result = subprocess.run(
                [sys.executable, str(SCRIPT), "--", root.name],
                cwd=temporary,
                capture_output=True,
                text=True,
                check=True,
            )
            self.assertFalse((Path(temporary) / "BAD").exists())
            counts = re.findall(r"batch (\d+)\.py +1 LOC", result.stdout)
            self.assertCountEqual(map(int, counts), range(130))
            self.assertRegex(result.stdout, r"page\.html +5 LOC")


if __name__ == "__main__":
    unittest.main()
