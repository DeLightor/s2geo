# Verification evidence

This record contains naturally observed defects and numerical discrepancies, not fault-injection demonstrations. Commit IDs refer to local repository history. A regression test protects each observation; the M2 entry describes a corrected comparison contract rather than an algorithmic fix.

## E1 — oracle ignored IEEE-754 fields

- **Discovery:** JSONL protocol testing during M1 against the M0 oracle.
- **Reproduction:** `latlng_to_cellid` with `lat_f64_hex=7ff8000000000000`, `lng_f64_hex=0000000000000000`, level 30.
- **Expected / observed:** reject NaN as a non-finite coordinate; the old request structure ignored the hex fields and silently interpreted absent decimal coordinates as zero.
- **Cause and correction:** JSON fields and decoding did not match the lossless protocol. Commit `700908f54d0d22d7068d7d4faeddb53cf3ce72f6` added strict 16-digit IEEE-754 decoding and finite checks.
- **Regression:** `TestLatLngHexProtocolAndValidation` in `tools/s2-oracle-go/main_test.go` also checks malformed hex.

## E2 — cube-corner face selection differed across backends

- **Discovery:** L1 differential test on Go arm64 versus MoonBit native and wasm-gc.
- **Reproduction:** latitude `35.264389682754654`, longitude `45` degrees, leaf level.
- **Expected / observed:** Go returned `4000000000000001`; native and wasm-gc returned `1555555555555555`. The observed sine values differed by one ULP (`3fe279a74590331d` versus `3fe279a74590331c`), changing the dominant face at a corner.
- **Cause and correction:** Go arm64 uses fused multiply-add during its trigonometric computation whereas ordinary MoonBit operations round separately. Commit `a5abe69f4c4a37f33107ba4cd9352a5a9601dad3` implements the bounded Go-compatible operations in software.
- **Regression:** `face corner regression retains Go leaf across backends` in `geometry_test.mbt`; exact integer IDs remain mandatory.

## E3 — ill-conditioned union cap comparison

- **Discovery:** L2 differential run, case `s2diff_l2_union_112`.
- **Reproduction:** raw union IDs `5400000000000000`, `6fa31c0000000000`, `94b2db80c6b00000`, `b400000000000000`.
- **Expected / observed:** the original fixed `1e-14` comparison rejected the center axis; native X was approximately `-0.9847348291691016` versus Go `-0.9847348291692269`. The cap heights were `1.7711432678238748` and `1.771143267824752`, a difference of approximately `8.77e-13`.
- **Cause and correction:** near cancellation in the approximate weighted centroid amplifies rounding, and the axis deviation propagates to the derived height. This was a defect in the original fixed-tolerance comparison, not evidence of a corrected arithmetic implementation: commit `d67f477db7295f2f3593b6194b515261f8950eba` adopted the documented condition-dependent axis comparison and height bound `1e-14 + 1.01 * dc`, with separate constituent containment checks. Core arithmetic was not changed to force equality.
- **Regression:** `union cap bound uses a stable weighted centroid` in `cellunion_test.mbt`, the persisted L2 vector in `testdata/l2_vectors.json`, and the L2 bound checks. Gate self-tests exercise rejection of excessive deviations; those injections are tests of the gate, not additional observed defects.

## E4 — cap/cell edge tangency false negative

- **Discovery:** M3 edge-boundary probe, reproduced against both the implementation and pinned Go reference.
- **Reproduction:** face 0, center IEEE-754 hex `(3fe10e66dc983965, 3fe94d1e3c94b217, bfd347b9131f70f1)`, height `3f91236bfd32bdf9`, point `(3fe58a0bfcf28f4a, 3fe58a0bfcf28f4a, bfd39bbc98b9e76f)`.
- **Expected / observed:** the cap and cell both contain the point, so a conservative intersection predicate must return true; Go reported false at the one-ULP edge tangency and the original equivalent predicate had the same failure.
- **Cause and correction:** rounding at the edge test can cross a strict predicate boundary. Commit `b878f6ead6c38a7aba98160db7f5e8ac7f8ea55a` adds conservative rounding margins; a true result here intentionally differs from the pinned Go reference.
- **Regression:** `m3 boundary probe` in `cap_test.mbt` and `testdata/l3_vectors.json`.

## E5 — accepted near-unit center missed a tangency

- **Discovery:** M3 conservative-predicate development after testing the initial margin.
- **Reproduction:** face 0, scale `0.99999999999998`, center `(0.1*scale, sqrt(0.99)*scale, 0)`, point `(sqrt(0.5), sqrt(0.5), 0)`, and cap height equal to half their squared distance.
- **Expected / observed:** the cell and cap contain the point and `may_intersect_cell` must return true; the initial fixed 32u margin still produced false.
- **Cause and correction:** the accepted center-length error can exceed a fixed rounding allowance. Commit `b878f6ead6c38a7aba98160db7f5e8ac7f8ea55a` includes that error in the linear margin and accounts for input magnitudes in the endpoint calculation.
- **Regression:** `cap cell tangency with accepted nearly unit center` in `cap_test.mbt`.
