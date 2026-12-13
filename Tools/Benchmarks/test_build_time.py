import contextlib
import io
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

import build_time


class BuildTimeTests(unittest.TestCase):
    def run_check(self, samples):
        output = io.StringIO()
        with patch.object(build_time, "resolve", side_effect=["old", "new"]) as resolve, \
                patch.object(subprocess, "check_output", return_value="Swift test"), \
                patch.object(build_time, "clean_build", side_effect=samples) as build, \
                contextlib.redirect_stdout(output), contextlib.redirect_stderr(io.StringIO()):
            status = build_time.main([])
        self.assertEqual([call.args[0] for call in resolve.call_args_list], ["0.1.0", "HEAD"])
        return status, output.getvalue(), [call.args[0] for call in build.call_args_list]

    def test_alternates_and_allows_exactly_twenty_percent_despite_outlier(self):
        status, output, order = self.run_check([100, 120, 999, 100, 105, 110])
        self.assertEqual(status, 0)
        self.assertEqual(order, ["old", "new", "new", "old", "old", "new"])
        result = json.loads(output)
        self.assertEqual(result["revisions"], {"baseline": "old", "candidate": "new"})
        self.assertEqual(result["samples_ns"]["candidate"], [120, 999, 110])
        self.assertEqual(result["median_ns"], {"baseline": 100, "candidate": 120})
        self.assertFalse(result["regression"])

    def test_repeated_regression_fails(self):
        status, output, _ = self.run_check([100, 121, 119, 100, 100, 122])
        self.assertEqual(status, 1)
        self.assertTrue(json.loads(output)["regression"])

    def test_failed_build_produces_no_comparison(self):
        status, output, _ = self.run_check([100, subprocess.CalledProcessError(1, ["swift"])])
        self.assertEqual(status, 2)
        self.assertEqual(output, "")

    def test_each_sample_uses_clean_committed_sources(self):
        with TemporaryDirectory() as root, patch.object(build_time, "ROOT", Path(root)):
            def git(*args):
                subprocess.run(["git", *args], cwd=root, check=True)

            git("init", "--quiet")
            source = Path(root) / "Package.swift"
            source.write_text("committed")
            git("add", "Package.swift")
            git("-c", "user.name=Test", "-c", "user.email=test@example.org",
                "commit", "--quiet", "--no-gpg-sign", "-m", "fixture")
            source.write_text("uncommitted")
            revision = build_time.resolve("HEAD")
            probe = ("from pathlib import Path\n"
                     "assert Path('Package.swift').read_text() == 'committed'\n"
                     "Path('.build').mkdir()")
            with patch.object(build_time, "BUILD", [sys.executable, "-c", probe]):
                for _ in range(2):
                    self.assertGreater(build_time.clean_build(revision), 0)
            self.assertFalse((Path(root) / ".build").exists())


if __name__ == "__main__":
    unittest.main()
