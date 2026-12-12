package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"math"
	"os"
	"strconv"

	"github.com/golang/geo/s2"
)

// Request represents a JSONL v1 differential oracle query.
type Request struct {
	ID         string `json:"id,omitempty"`
	Op         string `json:"op"`
	LatF64Hex  string `json:"lat_f64_hex"`
	LngF64Hex  string `json:"lng_f64_hex"`
	Level      int    `json:"level"`
	CellIDHex  string `json:"cell_id_hex"`
	OtherIDHex string `json:"other_id_hex"`
	Token      string `json:"token"`
	Face       int    `json:"face"`
	PosHex     string `json:"pos_hex"`
	MaxOutput  int    `json:"max_output"`
}

// Response represents a JSONL v1 differential oracle result using lossless 16-char hex
// for 64-bit CellIDs and IEEE-754 float64 bit patterns.
type Response struct {
	ID               string   `json:"id,omitempty"`
	Op               string   `json:"op"`
	OK               bool     `json:"ok"`
	Error            string   `json:"error,omitempty"`
	CellIDHex        string   `json:"cell_id_hex,omitempty"`
	Token            string   `json:"token,omitempty"`
	Face             int      `json:"face"`
	Level            int      `json:"level"`
	LatF64Hex        string   `json:"lat_f64_hex,omitempty"`
	LngF64Hex        string   `json:"lng_f64_hex,omitempty"`
	RangeMinHex      string   `json:"range_min_hex,omitempty"`
	RangeMaxHex      string   `json:"range_max_hex,omitempty"`
	ChildrenHex      []string `json:"children_hex,omitempty"`
	EdgeNeighborsHex []string `json:"edge_neighbors_hex,omitempty"`
	NeighborsHex     []string `json:"neighbors_hex,omitempty"`
	Contains         bool     `json:"contains"`
	Intersects       bool     `json:"intersects"`
}

func f64Hex(v float64) string {
	return fmt.Sprintf("%016x", math.Float64bits(v))
}

func parseF64Hex(s string) (float64, bool) {
	if len(s) != 16 {
		return 0, false
	}
	for _, c := range s {
		if !(c >= '0' && c <= '9' || c >= 'a' && c <= 'f') {
			return 0, false
		}
	}
	bits, err := strconv.ParseUint(s, 16, 64)
	return math.Float64frombits(bits), err == nil
}

func parseID(s string) (s2.CellID, bool) {
	if len(s) != 16 {
		return 0, false
	}
	for _, c := range s {
		if !(c >= '0' && c <= '9' || c >= 'a' && c <= 'f') {
			return 0, false
		}
	}
	n, err := strconv.ParseUint(s, 16, 64)
	return s2.CellID(n), err == nil
}

func cellHex(id s2.CellID) string { return fmt.Sprintf("%016x", uint64(id)) }

func handleRequest(req Request) Response {
	switch req.Op {
	case "latlng_to_cellid":
		lat, latOK := parseF64Hex(req.LatF64Hex)
		lng, lngOK := parseF64Hex(req.LngF64Hex)
		if !latOK || !lngOK {
			return Response{ID: req.ID, Op: req.Op, OK: false, Error: "invalid_f64_hex"}
		}
		if math.IsNaN(lat) || math.IsInf(lat, 0) || math.IsNaN(lng) || math.IsInf(lng, 0) {
			return Response{ID: req.ID, Op: req.Op, OK: false, Error: "non_finite_coordinate"}
		}
		if req.Level < 0 || req.Level > 30 {
			return Response{ID: req.ID, Op: req.Op, OK: false, Error: "invalid_level"}
		}
		if lat < -90 || lat > 90 || lng < -180 || lng > 180 {
			return Response{ID: req.ID, Op: req.Op, OK: false, Error: "coordinate_out_of_range"}
		}
		ll := s2.LatLngFromDegrees(lat, lng)
		cid := s2.CellIDFromLatLng(ll).Parent(req.Level)
		center := cid.LatLng()
		return Response{
			ID:        req.ID,
			Op:        req.Op,
			OK:        true,
			CellIDHex: fmt.Sprintf("%016x", uint64(cid)),
			Token:     cid.ToToken(),
			Face:      cid.Face(),
			Level:     cid.Level(),
			LatF64Hex: f64Hex(center.Lat.Degrees()),
			LngF64Hex: f64Hex(center.Lng.Degrees()),
		}
	case "token_to_cellid":
		cid := s2.CellIDFromToken(req.Token)
		if !cid.IsValid() || len(req.Token) == 0 || len(req.Token) > 16 {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_token"}
		}
		return Response{ID: req.ID, Op: req.Op, OK: true, CellIDHex: cellHex(cid), Token: cid.ToToken(), Face: cid.Face(), Level: cid.Level()}
	case "cell_info", "parent", "all_neighbors", "relation":
		cid, ok := parseID(req.CellIDHex)
		if !ok || !cid.IsValid() {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_cell_id_hex"}
		}
		resp := Response{ID: req.ID, Op: req.Op, OK: true, CellIDHex: cellHex(cid), Token: cid.ToToken(), Face: cid.Face(), Level: cid.Level()}
		switch req.Op {
		case "parent":
			if req.Level < 0 || req.Level > cid.Level() {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_level"}
			}
			resp.CellIDHex = cellHex(cid.Parent(req.Level))
		case "cell_info":
			resp.RangeMinHex = cellHex(cid.RangeMin())
			resp.RangeMaxHex = cellHex(cid.RangeMax())
			if !cid.IsLeaf() {
				for _, c := range cid.Children() {
					resp.ChildrenHex = append(resp.ChildrenHex, cellHex(c))
				}
			}
			for _, c := range cid.EdgeNeighbors() {
				resp.EdgeNeighborsHex = append(resp.EdgeNeighborsHex, cellHex(c))
			}
		case "relation":
			other, ok := parseID(req.OtherIDHex)
			if !ok || !other.IsValid() {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_cell_id_hex"}
			}
			resp.Contains, resp.Intersects = cid.Contains(other), cid.Intersects(other)
		case "all_neighbors":
			if req.Level < cid.Level() || req.Level > 30 {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_level"}
			}
			count := (uint64(4) << uint(req.Level-cid.Level())) + 4
			if req.MaxOutput < 0 || count > uint64(req.MaxOutput) {
				return Response{ID: req.ID, Op: req.Op, Error: "resource_limit"}
			}
			for _, c := range cid.AllNeighbors(req.Level) {
				resp.NeighborsHex = append(resp.NeighborsHex, cellHex(c))
			}
		}
		return resp
	default:
		return Response{ID: req.ID, Op: req.Op, OK: false, Error: "unsupported_op"}
	}
}

func runStream(r io.Reader, w io.Writer) error {
	scanner := bufio.NewScanner(r)
	scanner.Buffer(make([]byte, 0, 64*1024), 4*1024*1024)
	enc := json.NewEncoder(w)
	enc.SetEscapeHTML(false)

	for scanner.Scan() {
		line := scanner.Bytes()
		if len(line) == 0 {
			continue
		}
		var req Request
		if err := json.Unmarshal(line, &req); err != nil {
			if err := enc.Encode(Response{OK: false, Error: "invalid_json"}); err != nil {
				return err
			}
			continue
		}
		if err := enc.Encode(handleRequest(req)); err != nil {
			return err
		}
	}
	return scanner.Err()
}

func main() {
	if err := runStream(os.Stdin, os.Stdout); err != nil {
		fmt.Fprintf(os.Stderr, "s2-oracle error: %v\n", err)
		os.Exit(1)
	}
}
