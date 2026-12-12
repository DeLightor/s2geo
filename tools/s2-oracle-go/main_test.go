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
		`{"id":"eq","op":"latlng_to_cellid","lat_deg":0,"lng_deg":0,"level":12}`,
		`{"id":"north_pole","op":"latlng_to_cellid","lat_deg":90,"lng_deg":0,"level":30}`,
		`{"id":"dateline_pos","op":"latlng_to_cellid","lat_deg":0,"lng_deg":180,"level":10}`,
		`{"id":"dateline_neg","op":"latlng_to_cellid","lat_deg":0,"lng_deg":-180,"level":10}`,
		`{"id":"bad_level","op":"latlng_to_cellid","lat_deg":10,"lng_deg":20,"level":31}`,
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
