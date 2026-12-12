package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"math"
	"os"
	"strconv"

	"github.com/golang/geo/r3"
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
	I          int    `json:"i"`
	J          int    `json:"j"`
	XF64Hex    string `json:"x_f64_hex"`
	YF64Hex    string `json:"y_f64_hex"`
	ZF64Hex    string `json:"z_f64_hex"`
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
	XF64Hex          string   `json:"x_f64_hex,omitempty"`
	YF64Hex          string   `json:"y_f64_hex,omitempty"`
	ZF64Hex          string   `json:"z_f64_hex,omitempty"`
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
	case "face_pos_level":
		if req.Face < 0 || req.Face >= 6 {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_face"}
		}
		if req.Level < 0 || req.Level > 30 {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_level"}
		}
		pos, ok := parseID(req.PosHex)
		if !ok || uint64(pos) >= uint64(1)<<61 {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_position"}
		}
		id := s2.CellIDFromFacePosLevel(req.Face, uint64(pos), req.Level)
		return Response{ID: req.ID, Op: req.Op, OK: true, CellIDHex: cellHex(id)}
	case "face_ij", "point_to_cellid":
		var x, y, z float64
		if req.Op == "face_ij" {
			if req.Face < 0 || req.Face >= 6 {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_face"}
			}
			if req.I < 0 || req.I >= 1<<30 || req.J < 0 || req.J >= 1<<30 {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_ij"}
			}
			stuv := func(s float64) float64 {
				if s >= 0.5 {
					return (1.0 / 3) * (4*s*s - 1)
				}
				return (1.0 / 3) * (1 - 4*(1-s)*(1-s))
			}
			u, v := stuv((float64(req.I)+0.5)/(1<<30)), stuv((float64(req.J)+0.5)/(1<<30))
			switch req.Face {
			case 0:
				x, y, z = 1, u, v
			case 1:
				x, y, z = -u, 1, v
			case 2:
				x, y, z = -u, -v, 1
			case 3:
				x, y, z = -1, -v, -u
			case 4:
				x, y, z = v, -1, -u
			case 5:
				x, y, z = v, u, -1
			}
		} else {
			var okx, oky, okz bool
			x, okx = parseF64Hex(req.XF64Hex)
			y, oky = parseF64Hex(req.YF64Hex)
			z, okz = parseF64Hex(req.ZF64Hex)
			if !okx || !oky || !okz {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_f64_hex"}
			}
			if math.IsNaN(x) || math.IsNaN(y) || math.IsNaN(z) || math.IsInf(x, 0) || math.IsInf(y, 0) || math.IsInf(z, 0) {
				return Response{ID: req.ID, Op: req.Op, Error: "non_finite_coordinate"}
			}
			if x == 0 && y == 0 && z == 0 {
				return Response{ID: req.ID, Op: req.Op, Error: "zero_vector"}
			}
		}
		id := s2.CellFromPoint(s2.Point{Vector: r3.Vector{X: x, Y: y, Z: z}}).ID()
		return Response{ID: req.ID, Op: req.Op, OK: true, CellIDHex: cellHex(id)}
	case "token_to_cellid":
		cid := s2.CellIDFromToken(req.Token)
		if !cid.IsValid() || len(req.Token) == 0 || len(req.Token) > 16 {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_token"}
		}
		return Response{ID: req.ID, Op: req.Op, OK: true, CellIDHex: cellHex(cid), Token: cid.ToToken(), Face: cid.Face(), Level: cid.Level()}
	case "cell_info", "parent", "all_neighbors", "relation", "next", "prev":
		cid, ok := parseID(req.CellIDHex)
		if !ok || !cid.IsValid() {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_cell_id_hex"}
		}
		resp := Response{ID: req.ID, Op: req.Op, OK: true, CellIDHex: cellHex(cid), Token: cid.ToToken(), Face: cid.Face(), Level: cid.Level()}
		switch req.Op {
		case "next":
			next := cid.Next()
			if !next.IsValid() {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_cell_id"}
			}
			resp.CellIDHex = cellHex(next)
		case "prev":
			prev := cid.Prev()
			if !prev.IsValid() {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_cell_id"}
			}
			resp.CellIDHex = cellHex(prev)
		case "parent":
			if req.Level < 0 || req.Level > cid.Level() {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_level"}
			}
			resp.CellIDHex = cellHex(cid.Parent(req.Level))
		case "cell_info":
			center, ll := cid.Point(), cid.LatLng()
			resp.XF64Hex, resp.YF64Hex, resp.ZF64Hex = f64Hex(center.X), f64Hex(center.Y), f64Hex(center.Z)
			resp.LatF64Hex, resp.LngF64Hex = f64Hex(ll.Lat.Degrees()), f64Hex(ll.Lng.Degrees())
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
