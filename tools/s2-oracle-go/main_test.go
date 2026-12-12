package main

import (
	"bytes"
	"encoding/json"
	"strings"
	"testing"

	"github.com/golang/geo/s2"
)

func TestLatLngToCellIDJSONLRoundTrip(t *testing.T) {
	input := strings.Join([]string{
		`{"id":"eq","op":"latlng_to_cellid","lat_f64_hex":"0000000000000000","lng_f64_hex":"0000000000000000","level":12}`,
		`{"id":"north_pole","op":"latlng_to_cellid","lat_f64_hex":"4056800000000000","lng_f64_hex":"0000000000000000","level":30}`,
		`{"id":"dateline_pos","op":"latlng_to_cellid","lat_f64_hex":"0000000000000000","lng_f64_hex":"4066800000000000","level":10}`,
		`{"id":"dateline_neg","op":"latlng_to_cellid","lat_f64_hex":"0000000000000000","lng_f64_hex":"c066800000000000","level":10}`,
		`{"id":"bad_level","op":"latlng_to_cellid","lat_f64_hex":"4024000000000000","lng_f64_hex":"4034000000000000","level":31}`,
	}, "\n") + "\n"

	var out bytes.Buffer
	if err := runStream(strings.NewReader(input), &out); err != nil {
		t.Fatalf("runStream failed: %v", err)
	}

	lines := strings.Split(strings.TrimSpace(out.String()), "\n")
	if len(lines) != 5 {
		t.Fatalf("expected 5 response lines, got %d", len(lines))
	}

	for i, line := range lines {
		var resp Response
		if err := json.Unmarshal([]byte(line), &resp); err != nil {
			t.Fatalf("line %d invalid json: %v", i, err)
		}
		if i < 4 {
			if !resp.OK {
				t.Fatalf("line %d (%s) expected OK, got error=%s", i, resp.ID, resp.Error)
			}
			if len(resp.CellIDHex) != 16 {
				t.Fatalf("line %d (%s) expected 16-char hex cell_id, got %q", i, resp.ID, resp.CellIDHex)
			}
			if len(resp.LatF64Hex) != 16 || len(resp.LngF64Hex) != 16 {
				t.Fatalf("line %d (%s) expected 16-char f64 hex", i, resp.ID)
			}
			parsed := s2.CellIDFromToken(resp.Token)
			if !parsed.IsValid() || parsed.Level() != resp.Level || parsed.Face() != resp.Face {
				t.Fatalf("line %d (%s) token round-trip mismatch: %v", i, resp.ID, resp)
			}
		} else {
			if resp.OK || resp.Error != "invalid_level" {
				t.Fatalf("line %d expected invalid_level error, got %+v", i, resp)
			}
		}
	}
}

func TestLatLngHexProtocolAndValidation(t *testing.T) {
	input := strings.Join([]string{
		`{"id":"zero","op":"latlng_to_cellid","lat_f64_hex":"0000000000000000","lng_f64_hex":"0000000000000000","level":30}`,
		`{"id":"nan","op":"latlng_to_cellid","lat_f64_hex":"7ff8000000000000","lng_f64_hex":"0000000000000000","level":30}`,
		`{"id":"bad","op":"latlng_to_cellid","lat_f64_hex":"0","lng_f64_hex":"0000000000000000","level":30}`,
	}, "\n") + "\n"
	var out bytes.Buffer
	if err := runStream(strings.NewReader(input), &out); err != nil {
		t.Fatal(err)
	}
	lines := strings.Split(strings.TrimSpace(out.String()), "\n")
	if len(lines) != 3 {
		t.Fatalf("got %d responses", len(lines))
	}
	var responses [3]Response
	for i, line := range lines {
		if err := json.Unmarshal([]byte(line), &responses[i]); err != nil {
			t.Fatal(err)
		}
	}
	if !responses[0].OK || responses[0].CellIDHex != "1000000000000001" {
		t.Fatalf("wrong zero response: %+v", responses[0])
	}
	if responses[1].OK || responses[1].Error != "non_finite_coordinate" {
		t.Fatalf("NaN accepted: %+v", responses[1])
	}
	if responses[2].OK || responses[2].Error != "invalid_f64_hex" {
		t.Fatalf("malformed hex accepted: %+v", responses[2])
	}
}

func TestCellOperations(t *testing.T) {
	cases := []struct {
		req   Request
		check func(Response) bool
	}{
		{Request{Op: "cell_info", CellIDHex: "1000000000000000"}, func(r Response) bool {
			return r.OK && r.Face == 0 && r.Level == 0 && r.Token == "1" &&
				r.RangeMinHex == "0000000000000001" && r.RangeMaxHex == "1fffffffffffffff" &&
				len(r.ChildrenHex) == 4 && r.ChildrenHex[0] == "0400000000000000" &&
				len(r.EdgeNeighborsHex) == 4 && r.EdgeNeighborsHex[0] == "b000000000000000"
		}},
		{Request{Op: "parent", CellIDHex: "1000000000000001", Level: 0}, func(r Response) bool {
			return r.OK && r.CellIDHex == "1000000000000000"
		}},
		{Request{Op: "token_to_cellid", Token: "b"}, func(r Response) bool {
			return r.OK && r.CellIDHex == "b000000000000000"
		}},
		{Request{Op: "cell_info", CellIDHex: "1"}, func(r Response) bool {
			return !r.OK && r.Error == "invalid_cell_id_hex"
		}},
	}
	for _, tc := range cases {
		got := handleRequest(tc.req)
		if !tc.check(got) {
			t.Errorf("%s: %+v", tc.req.Op, got)
		}
	}
}

func TestConversionsAndTraversal(t *testing.T) {
	cases := []struct {
		req  Request
		want string
	}{
		{Request{Op: "face_pos_level", Face: 5, PosHex: "0000000000000000", Level: 1}, "a400000000000000"},
		{Request{Op: "face_ij", Face: 0, I: 536870912, J: 536870912}, "1000000000000001"},
		{Request{Op: "point_to_cellid", XF64Hex: "3ff0000000000000", YF64Hex: "0000000000000000", ZF64Hex: "0000000000000000"}, "1000000000000001"},
		{Request{Op: "next", CellIDHex: "1000000000000000"}, "3000000000000000"},
		{Request{Op: "prev", CellIDHex: "3000000000000000"}, "1000000000000000"},
	}
	for _, c := range cases {
		got := handleRequest(c.req)
		if !got.OK || got.CellIDHex != c.want {
			t.Errorf("%s: %+v want %s", c.req.Op, got, c.want)
		}
	}
}

func TestCellInfoIncludesFloatCenters(t *testing.T) {
	r := handleRequest(Request{Op: "cell_info", CellIDHex: "1000000000000000"})
	if !r.OK || r.XF64Hex != "3ff0000000000000" || r.YF64Hex != "0000000000000000" || r.ZF64Hex != "0000000000000000" || r.LatF64Hex != "0000000000000000" || r.LngF64Hex != "0000000000000000" {
		t.Fatalf("unexpected center: %+v", r)
	}
}

func TestCellGeometry(t *testing.T) {
	r := handleRequest(Request{Op: "cell_geometry", CellIDHex: "1000000000000000", XF64Hex: "3ff0000000000000", YF64Hex: "0000000000000000", ZF64Hex: "0000000000000000", OtherIDHex: "3000000000000000"})
	if !r.OK || len(r.VerticesHex) != 4 || !r.ContainsPoint || r.Contains || r.Intersects || r.ExactAreaHex == "" || r.ApproxAreaHex == "" || r.AverageAreaHex == "" {
		t.Fatalf("unexpected geometry: %+v", r)
	}
	bad := handleRequest(Request{Op: "cell_geometry", CellIDHex: "0000000000000000"})
	if bad.OK || bad.Error != "invalid_cell_id_hex" {
		t.Fatalf("invalid ID accepted: %+v", bad)
	}
}

func TestM2CellAndUnionBounds(t *testing.T) {
	cell := handleRequest(Request{Op: "cell_geometry", CellIDHex: "1000000000000000", OtherIDHex: "1000000000000000", XF64Hex: f64Hex(1), YF64Hex: f64Hex(0), ZF64Hex: f64Hex(0)})
	union := handleRequest(Request{Op: "cell_union", CellIDsHex: []string{"1000000000000000"}, CellIDHex: "1000000000000000"})
	for _, result := range []Response{cell, union} {
		if !result.OK || len(result.RectBoundsHex) != 4 || len(result.CapBoundsHex) != 4 || result.AverageAreaHex == "" {
			t.Fatalf("missing bounds or average area: %+v", result)
		}
	}
}

func TestCapGeometry(t *testing.T) {
	r := handleRequest(Request{Op: "cap_geometry", CellIDHex: "1000000000000000", XF64Hex: "3ff0000000000000", YF64Hex: "0000000000000000", ZF64Hex: "0000000000000000", OtherXF64Hex: "bff0000000000000", OtherYF64Hex: "0000000000000000", OtherZF64Hex: "0000000000000000", HeightF64Hex: "3ff0000000000000", OtherHeightF64Hex: "0000000000000000"})
	if !r.OK || r.ContainsPoint || r.Contains || r.Intersects || !r.ContainsCell || !r.IntersectsCell || r.HeightF64Hex == "" || r.RadiusF64Hex == "" || r.AreaF64Hex == "" {
		t.Fatalf("unexpected cap: %+v", r)
	}
}

func TestCellUnionGeometry(t *testing.T) {
	r := handleRequest(Request{Op: "cell_union", CellIDsHex: []string{"1c00000000000000", "0400000000000000", "0c00000000000000", "1400000000000000", "0400000000000000"}, OtherIDsHex: []string{"0c00000000000000"}, CellIDHex: "1000000000000000"})
	if !r.OK || len(r.CellIDsHex) != 1 || r.CellIDsHex[0] != "1000000000000000" || !r.ContainsCell || !r.IntersectsCell || len(r.DifferenceIDsHex) != 3 || !r.Contains || !r.Intersects {
		t.Fatalf("unexpected union: %+v", r)
	}
}

func TestRectGeometry(t *testing.T) {
	r := handleRequest(Request{Op: "rect_geometry", LatF64Hex: f64Hex(0), LngF64Hex: f64Hex(170), LatSizeF64Hex: f64Hex(20), LngSizeF64Hex: f64Hex(60), OtherLatF64Hex: f64Hex(0), OtherLngF64Hex: f64Hex(-179), OtherLatSizeF64Hex: f64Hex(0), OtherLngSizeF64Hex: f64Hex(0), XF64Hex: f64Hex(-1), YF64Hex: f64Hex(0), ZF64Hex: f64Hex(0), CellIDHex: "7000000000000000"})
	if !r.OK || !r.Contains || !r.Intersects || !r.ContainsPoint || len(r.RectBoundsHex) != 4 || len(r.UnionBoundsHex) != 4 || len(r.IntersectionBoundsHex) != 4 {
		t.Fatalf("unexpected rectangle: %+v", r)
	}
}

func TestM2ExtendedGeometryFields(t *testing.T) {
	r := handleRequest(Request{Op: "cap_geometry", CellIDHex: "1000000000000000", XF64Hex: f64Hex(1), YF64Hex: f64Hex(0), ZF64Hex: f64Hex(0), OtherXF64Hex: f64Hex(0), OtherYF64Hex: f64Hex(1), OtherZF64Hex: f64Hex(0), HeightF64Hex: f64Hex(0.5), OtherHeightF64Hex: f64Hex(0.25)})
	encoded, err := json.Marshal(r)
	if err != nil {
		t.Fatal(err)
	}
	var fields map[string]any
	if err := json.Unmarshal(encoded, &fields); err != nil {
		t.Fatal(err)
	}
	for _, field := range []string{"added_cap_hex", "union_cap_hex", "cap_rect_hex", "angle_cap_hex", "area_cap_hex"} {
		if lenValue, ok := fields[field].([]any); !ok || len(lenValue) != 4 {
			t.Errorf("missing %s: %s", field, encoded)
		}
	}
}

func TestCoverCapRequest(t *testing.T) {
	req := Request{ID: "cover", Op: "cover_cap", XF64Hex: f64Hex(1), YF64Hex: f64Hex(0), ZF64Hex: f64Hex(0), HeightF64Hex: f64Hex(0.1), MinLevel: 1, MaxLevel: 4, LevelMod: 1, MaxCells: 8}
	got := handleRequest(req)
	if !got.OK || len(got.CellIDsHex) == 0 {
		t.Fatalf("expected cap covering: %+v", got)
	}
	req.MinLevel = 5
	if bad := handleRequest(req); bad.OK {
		t.Fatalf("accepted invalid options: %+v", bad)
	}
}
