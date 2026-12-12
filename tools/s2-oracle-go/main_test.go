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
