import subprocess
import sys
import unittest

import compare


class DiagnosticComparisonTests(unittest.TestCase):
    def test_java_columns(self):
        source = "π\r\n\t😀Z\rEND".encode()
        self.assertEqual(compare.byte_offset(source, 2, 11, "SANY"), source.index(b"Z"))
        self.assertEqual(compare.byte_offset(source, 2, 10, "PlusCal"), source.index(b"Z"))
        self.assertEqual(compare.byte_offset(source, 3, 1, "SANY"), source.index(b"END"))

    def test_distinguish_insertion_and_token(self):
        source = b"X == (1 + )"
        raw = '***Parse Error***\nEncountered ")" at line 1, column 11 and token "+"'
        ref = compare.reference("SANY", source, False, raw)
        self.assertEqual(ref["text"], ")")
        self.assertEqual(compare.compare(source, ref, dict(ref, end=10, text="")), ["range"])
        self.assertEqual(compare.compare(source, ref, dict(ref, start=9)), ["location"])
        changed = dict(ref, message=ref["message"].replace("+", "-"))
        self.assertEqual(compare.compare(source, ref, changed), ["message"])

    def test_line_only(self):
        source = b"INIT A\r\nINIT B"
        raw = "TLC found an error in the configuration file at line 2\nThe keyword INIT appeared twice."
        ref = compare.reference("TLCConfig", source, False, raw)
        self.assertNotIn("start", ref)
        self.assertEqual(compare.compare(source, ref, dict(ref, start=8)), ["limited-precision"])
        self.assertIn("location", compare.compare(source, ref, dict(ref, start=0)))

    def test_downstream(self):
        raw = "Parsing completed.\nUnrecoverable error:\n -- Call of non-existent procedure P"
        ref = compare.reference("PlusCal", b"", False, raw)
        self.assertIn("downstream-only", compare.compare(b"", ref, {"accepted": True}))

    def test_reject_unknown_failure(self):
        for grammar in ("SANY", "TLCConfig", "PlusCal"):
            for raw in ("", "Unrecoverable error:\n -- Unknown error", "java.lang.StackOverflowError"):
                with self.assertRaises(ValueError):
                    compare.reference(grammar, b"", False, raw)

    def test_missing_and_duplicate_output(self):
        for actual in ([], ["one"], ["one", "one", "two"]):
            with self.assertRaises(ValueError):
                compare.require_cases(["one", "two"], actual)

    def test_nonzero_process_exit(self):
        with self.assertRaises(subprocess.CalledProcessError):
            compare.run([sys.executable, "-c", "print('REJECT'); exit(3)"])
