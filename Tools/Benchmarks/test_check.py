import contextlib
import csv
import io
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
import unittest

import check


SYNTAX_HEADER = (
    "workload,size,sample,construction_ns,traversal_ns,parent_20_ns,edit_ns,"
    "printing_ns,release_ns,expressions,tokens,output_bytes"
)
DOCUMENT_HEADER = "modules,definitions,reused,sample,full_ns,incremental_ns"


def write_capture(directory, revision, traversal=None, peak=None, identity=None):
    directory.mkdir()
    platform = {
        "host": "synthetic-host", "system": "Linux", "release": "6.14",
        "architecture": "aarch64", "swift": "Swift version 6.4", "configuration": "release",
    }
    if identity:
        platform.update(identity)
    metadata = {"schema": 1, "revision": revision, "platform": platform, "runs": 3, "syntax_samples": 3}
    (directory / "metadata.json").write_text(json.dumps(metadata), encoding="utf-8")
    rss = ["benchmark,run,peak_rss_bytes"]
    for run in range(1, 4):
        syntax = [SYNTAX_HEADER]
        document = [DOCUMENT_HEADER]
        for workload in ("nestedGroups", "wideDeclarations"):
            for size in (1000, 10000):
                for sample in range(1, 4):
                    cost = traversal(run, sample) if traversal and (workload, size) == ("nestedGroups", 10000) else 200_000
                    syntax.append(f"{workload},{size},{sample},100000,{cost},1000,300000,400000,500000,{size},{size * 3},100")
        for modules in (1, 10, 100):
            for sample in range(1, 6):
                document.append(f"{modules},10000,{modules - 1},{sample},30000000,4000000")
        (directory / f"SyntaxBenchmarks.{run:03d}.csv").write_text("\n".join(syntax) + "\n", encoding="utf-8")
        (directory / f"DocumentBenchmarks.{run:03d}.csv").write_text("\n".join(document) + "\n", encoding="utf-8")
        rss.append(f"SyntaxBenchmarks,{run},{peak(run) if peak else 20_000_000}")
        rss.append(f"DocumentBenchmarks,{run},40000000")
    (directory / "rss.csv").write_text("\n".join(rss) + "\n", encoding="utf-8")


class CompareTests(unittest.TestCase):
    def setUp(self):
        temporary = TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.directory = Path(temporary.name)
        write_capture(self.directory / "baseline", "baseline")

    def compare(self):
        output, error = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(error):
            status = check.main(["compare", str(self.directory / "baseline"), str(self.directory / "candidate")])
        return status, output.getvalue(), error.getvalue()

    def test_isolated_outlier_process_and_sample_leave_comparison_green(self):
        write_capture(
            self.directory / "candidate", "candidate",
            traversal=lambda run, sample: 100_000_000 if run == 3 or sample == 1 else 220_000,
            peak=lambda run: 100_000_000 if run == 2 else 21_000_000,
        )
        status, output, error = self.compare()
        self.assertEqual(status, 0)
        self.assertEqual(error, "")
        self.assertIn("0 regression(s) across 32 metrics", output)

    def test_repeated_timing_and_memory_regressions_fail(self):
        write_capture(self.directory / "candidate", "candidate",
                      traversal=lambda run, sample: 300_000 if run != 1 else 100_000,
                      peak=lambda run: 24_000_000)
        status, output, error = self.compare()
        self.assertEqual(status, 1)
        self.assertEqual(error, "")
        self.assertIn("REGRESSION SyntaxBenchmarks/nestedGroups/10000/traversal_ns", output)
        self.assertIn("REGRESSION SyntaxBenchmarks/peak_rss", output)
        self.assertIn("2 regression(s) across 32 metrics", output)

    def test_missing_csv_run_is_invalid_evidence(self):
        candidate = self.directory / "candidate"
        write_capture(candidate, "candidate")
        (candidate / "DocumentBenchmarks.003.csv").unlink()
        status, output, error = self.compare()
        self.assertEqual(status, 2)
        self.assertEqual(output, "")
        self.assertIn("missing CSV run(s): DocumentBenchmarks.003.csv", error)

    def test_incomplete_sample_and_missing_rss_are_rejected(self):
        candidate = self.directory / "candidate"
        write_capture(candidate, "candidate")
        run = candidate / "SyntaxBenchmarks.001.csv"
        original = run.read_text(encoding="utf-8")
        run.write_text("\n".join(original.splitlines()[:-1]) + "\n", encoding="utf-8")
        status, _, error = self.compare()
        self.assertEqual(status, 2)
        self.assertIn("incomplete samples", error)

        run.write_text(original, encoding="utf-8")
        rss = candidate / "rss.csv"
        lines = rss.read_text(encoding="utf-8").splitlines()
        rss.write_text("\n".join(lines[:-1]) + "\n", encoding="utf-8")
        status, _, error = self.compare()
        self.assertEqual(status, 2)
        self.assertIn("missing peak RSS run(s) for DocumentBenchmarks", error)

    def test_different_host_is_rejected(self):
        write_capture(self.directory / "candidate", "candidate", identity={"host": "another-host"})
        status, _, error = self.compare()
        self.assertEqual(status, 2)
        self.assertIn("incompatible host", error)

    def test_changed_deterministic_counter_is_rejected(self):
        candidate = self.directory / "candidate"
        write_capture(candidate, "candidate")
        for path in candidate.glob("SyntaxBenchmarks.*.csv"):
            with path.open(newline="", encoding="utf-8") as file:
                rows = list(csv.reader(file))
            for row in rows[1:]:
                row[-1] = "101"
            with path.open("w", newline="", encoding="utf-8") as file:
                csv.writer(file).writerows(rows)
        status, _, error = self.compare()
        self.assertEqual(status, 2)
        self.assertIn("workload counters differ", error)

    def test_capture_records_rss_for_each_synthetic_child(self):
        baseline = self.directory / "baseline"
        binary_paths = []
        for name in ("SyntaxBenchmarks", "DocumentBenchmarks"):
            source = baseline / f"{name}.001.csv"
            command = self.directory / name
            command.write_text(
                f"#!{sys.executable}\nfrom pathlib import Path\n"
                f"print(Path({str(source)!r}).read_text(encoding='utf-8'), end='')\n",
                encoding="utf-8",
            )
            command.chmod(0o700)
            binary_paths.append(str(command))
        captured = self.directory / "captured"
        # The Python interpreter also supports --version. This keeps the
        # capture's executable and compiler metadata paths synthetic.
        with contextlib.redirect_stdout(io.StringIO()):
            status = check.main(["capture", str(captured), "--syntax", binary_paths[0],
                                 "--document", binary_paths[1], "--swift", sys.executable,
                                 "--revision", "synthetic", "--runs", "3", "--syntax-samples", "3"])
        self.assertEqual(status, 0)
        metrics = check.read_evidence(captured)
        self.assertEqual(metrics.revision, "synthetic")
        self.assertEqual(set(metrics.peak_rss), {"SyntaxBenchmarks", "DocumentBenchmarks"})
        self.assertTrue(all(peak > 0 for peak in metrics.peak_rss.values()))


if __name__ == "__main__":
    unittest.main()
