#!/usr/bin/env python3
"""Check the differential harness rejects missing and mismatched results."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import diff_gate
import diff_l2

ROOT = Path(__file__).resolve().parents[1]

class GateTests(unittest.TestCase):
    def test_summary_requires_nonempty_exact_counts_and_zero_exit(self):
        good = "Total tests: 3, passed: 3, failed: 0."
        self.assertTrue(diff_gate.valid_test_summary(0, good, 3))
        self.assertFalse(diff_gate.valid_test_summary(0, good, 0))
        self.assertFalse(diff_gate.valid_test_summary(1, good, 3))
        self.assertFalse(diff_gate.valid_test_summary(0, "Total tests: 0, passed: 0, failed: 0.", 3))
        self.assertFalse(diff_gate.valid_test_summary(0, "Total tests: 3, passed: 2, failed: 1.", 3))
        self.assertFalse(diff_gate.valid_test_summary(0, "", 3))

    def test_missing_or_mismatched_oracle_response_rejected(self):
        with tempfile.TemporaryDirectory(dir=os.environ["TMPDIR"]) as directory:
            binary = Path(directory) / "oracle"
            for response in ("", '{"id":"wrong","op":"cell_info","ok":true}\n'):
                binary.write_text("#!/bin/sh\nprintf '%s' '" + response + "'\n")
                binary.chmod(0o700)
                with self.assertRaises(RuntimeError):
                    diff_gate.exchange(binary, [{"id":"expected", "op":"cell_info"}])

    def test_missing_target_is_rejected(self):
        p = subprocess.run([sys.executable, str(ROOT / "scripts/diff_gate.py"), "--tier", "L1",
                            "--seed", "20261212", "--targets", "native"], cwd=ROOT,
                           text=True, capture_output=True)
        self.assertNotEqual(p.returncode, 0)
        self.assertIn("requires native,js,wasm-gc", p.stderr)

    def test_l2_rejects_missing_required_opcode_coverage(self):
        with self.assertRaises(RuntimeError):
            diff_gate.require_l2_coverage({"cell_geometry"})

    def test_union_axis_tolerances_follow_condition_number(self):
        self.assertEqual(diff_l2.axis_tolerance(1.0), 1e-14)
        self.assertAlmostEqual(diff_l2.axis_tolerance(24000.0), 32 * 2**-53 * 24000.0)
        self.assertEqual(diff_l2.axis_tolerance(float("inf")), 1e-9)
        for value in (-1.0, float("nan")):
            with self.assertRaises(ValueError):
                diff_l2.axis_tolerance(value)

    def test_l2_invalid_responses_must_match_each_expected_error(self):
        diff_l2.verify_invalid_responses([{"ok": False, "error": "invalid_point"}], ["invalid_point"])
        for rows in ([], [{"ok": True, "error": "invalid_point"}], [{"ok": False, "error": "wrong"}]):
            with self.assertRaises(RuntimeError):
                diff_l2.verify_invalid_responses(rows, ["invalid_point"])

    def test_l2_bounds_require_complete_oracle_values(self):
        for result in ({}, {"rect_bounds_hex": ["0"] * 4, "cap_bounds_hex": ["0"] * 3}):
            with self.assertRaises((KeyError, RuntimeError)):
                diff_l2.emit_bounds("cell", result)

    def test_wrong_id_and_boolean_really_fail_on_all_targets(self):
        fixture = ROOT / "s2_gate_selfcheck_test.mbt"
        if fixture.exists():
            self.fail("refusing to overwrite self-check fixture")
        try:
            fixture.write_text(
                '///|\ntest "s2_gate_wrong_id" { assert_eq(@s2geo.CellId::from_face(0).map(fn(x) { x.raw() }), Ok(0x3000000000000000UL)) }\n'
                '///|\ntest "s2_gate_wrong_bool" { assert_eq(@s2geo.CellId::from_face(0).unwrap().is_face(), false) }\n'
            )
            for target in diff_gate.TARGETS:
                p = subprocess.run(["moon", "test", "--target", target, "--filter", "s2_gate_wrong_*"],
                                   cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                self.assertNotEqual(p.returncode, 0, target + ": " + p.stdout)
                self.assertIn("Total tests: 2, passed: 0, failed: 2.", p.stdout)
        finally:
            fixture.unlink(missing_ok=True)

if __name__ == "__main__":
    unittest.main()
