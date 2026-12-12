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
import diff_l3

ROOT = Path(__file__).resolve().parents[1]

class GateTests(unittest.TestCase):
    def test_l3_corpus_and_output_fail_closed(self):
        self.assertTrue(diff_l3.corpus(ROOT / 'testdata/l3_vectors.json'))
        self.assertEqual(diff_l3.parse_coverings('L3|0|empty\nL3|0|10\n', 1), [[16]])
        for output in ('', 'L3|0|10\n', 'L3|1|empty\n', 'L3|0|empty\nL3|0|oops\n'):
            with self.assertRaises(RuntimeError):
                diff_l3.parse_coverings(output, 1)
        with tempfile.TemporaryDirectory(dir=os.environ.get('TMPDIR')) as directory:
            path = Path(directory) / 'vectors.json'
            path.write_text('{}')
            with self.assertRaises(RuntimeError):
                diff_l3.corpus(path)

    def test_l3_missing_coverage_fault_fails_on_all_backends(self):
        fixture = ROOT / 's2_gate_selfcheck_test.mbt'
        if fixture.exists():
            self.fail('refusing to overwrite self-check fixture')
        case = ('cap', (1.0, 0.0, 0.0, 0.1), (0, 4, 1, 8))
        body = diff_l3.emit_case(0, case).replace('normalized0.contains_point(point)', 'false')
        fixture.write_text('///|\ntest "s2_gate_l3_fault" {\n' + body + '\n}\n')
        try:
            for target in diff_gate.TARGETS:
                p = subprocess.run(['moon', 'test', '--target', target, '--filter', 's2_gate_l3_fault'], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                self.assertNotEqual(p.returncode, 0, target + ': ' + p.stdout)
                self.assertIn('Total tests: 1, passed: 0, failed: 1.', p.stdout)
        finally:
            fixture.unlink(missing_ok=True)

    def test_summary_requires_nonempty_exact_counts_and_zero_exit(self):
        good = "Total tests: 3, passed: 3, failed: 0."
        self.assertTrue(diff_gate.valid_test_summary(0, good, 3))
        self.assertFalse(diff_gate.valid_test_summary(0, good, 0))
        self.assertFalse(diff_gate.valid_test_summary(1, good, 3))
        self.assertFalse(diff_gate.valid_test_summary(0, "Total tests: 0, passed: 0, failed: 0.", 3))
        self.assertFalse(diff_gate.valid_test_summary(0, "Total tests: 3, passed: 2, failed: 1.", 3))
        self.assertFalse(diff_gate.valid_test_summary(0, "", 3))

    def test_missing_or_mismatched_oracle_response_rejected(self):
        with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as directory:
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
        diff_gate.require_l2_coverage(diff_gate.L2_REQUIRED_OPS)
        for op in diff_gate.L2_REQUIRED_OPS:
            with self.assertRaises(RuntimeError):
                diff_gate.require_l2_coverage(diff_gate.L2_REQUIRED_OPS - {op})
        with self.assertRaises(RuntimeError):
            diff_gate.require_l2_coverage(set())

    def test_persisted_vectors_fail_closed(self):
        corpus = diff_l2.load_persistent_vectors(ROOT / "testdata/l2_vectors.json")
        self.assertEqual(set(corpus), diff_gate.L2_REQUIRED_OPS)
        with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as directory:
            path = Path(directory) / "vectors.json"
            for data in ("{}", '{"cell_geometry": []}', "null"):
                path.write_text(data)
                with self.assertRaises((RuntimeError, TypeError)):
                    diff_l2.load_persistent_vectors(path)
        with self.assertRaises(RuntimeError):
            diff_l2.incorporate_persistent([], corpus["cell_union"])

    def test_union_axis_tolerances_follow_condition_number(self):
        self.assertEqual(diff_l2.axis_tolerance(1.0), 1e-14)
        self.assertAlmostEqual(diff_l2.axis_tolerance(24000.0), 32 * 2**-53 * 24000.0)
        self.assertEqual(diff_l2.axis_tolerance(float("inf")), 1e-9)
        for value in (-1.0, float("nan")):
            with self.assertRaises(ValueError):
                diff_l2.axis_tolerance(value)

    def test_union_height_bound_accepts_measured_drift_and_rejects_excess(self):
        values = [diff_gate.fhex(x) for x in (1.0 + 1e-13, 0.0, 0.0, 0.5 + 5e-14)]
        good = diff_l2.emit_union_cap_comparison("cap", values, [1e-9] * 3)
        axis_bad = diff_l2.emit_union_cap_comparison("cap", values, [1e-14] * 3)
        values[3] = diff_gate.fhex(0.5 + 1.4e-13)
        tight_bad = diff_l2.emit_union_cap_comparison("cap", values, [1e-9] * 3)
        values[3] = diff_gate.fhex(0.5 + 1e-11)
        bad = diff_l2.emit_union_cap_comparison("cap", values, [1e-9] * 3)
        fixture = ROOT / "s2_gate_selfcheck_test.mbt"
        if fixture.exists():
            self.fail("refusing to overwrite self-check fixture")
        try:
            setup = "  let cap = @s2geo.Cap::from_center_height(@s2geo.Point3::new(1.0, 0.0, 0.0).unwrap(), 0.5).unwrap()\n"
            fixture.write_text('///|\ntest "s2_gate_height_good" {\n' + setup + "\n".join(good) + '\n}\n///|\ntest "s2_gate_height_bad" {\n' + setup + "\n".join(bad) + '\n}\n///|\ntest "s2_gate_height_tight_bad" {\n' + setup + "\n".join(tight_bad) + '\n}\n///|\ntest "s2_gate_height_axis_bad" {\n' + setup + "\n".join(axis_bad) + "\n}\n")
            for target in diff_gate.TARGETS:
                p = subprocess.run(["moon", "test", "--target", target, "--filter", "s2_gate_height_*"], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                self.assertNotEqual(p.returncode, 0, target + ": " + p.stdout)
                self.assertIn("Total tests: 4, passed: 1, failed: 3.", p.stdout)
                self.assertIn("s2_gate_height_bad", p.stdout)
        finally:
            fixture.unlink(missing_ok=True)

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
