package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"math"
	"os"

	"github.com/golang/geo/s2"
)

// Request represents a JSONL v1 differential oracle query.
type Request struct {
	ID     string  `json:"id,omitempty"`
	Op     string  `json:"op"`
	LatDeg float64 `json:"lat_deg"`
	LngDeg float64 `json:"lng_deg"`
	Level  int     `json:"level"`
}

// Response represents a JSONL v1 differential oracle result using lossless 16-char hex
// for 64-bit CellIDs and IEEE-754 float64 bit patterns.
type Response struct {
	ID        string `json:"id,omitempty"`
	Op        string `json:"op"`
	OK        bool   `json:"ok"`
	Error     string `json:"error,omitempty"`
	CellIDHex string `json:"cell_id_hex,omitempty"`
	Token     string `json:"token,omitempty"`
	Face      int    `json:"face,omitempty"`
	Level     int    `json:"level,omitempty"`
	LatF64Hex string `json:"lat_f64_hex,omitempty"`
	LngF64Hex string `json:"lng_f64_hex,omitempty"`
}

func f64Hex(v float64) string {
	return fmt.Sprintf("%016x", math.Float64bits(v))
}

func handleRequest(req Request) Response {
	switch req.Op {
	case "latlng_to_cellid":
		if math.IsNaN(req.LatDeg) || math.IsInf(req.LatDeg, 0) || math.IsNaN(req.LngDeg) || math.IsInf(req.LngDeg, 0) {
			return Response{ID: req.ID, Op: req.Op, OK: false, Error: "non_finite_coordinate"}
		}
		if req.Level < 0 || req.Level > 30 {
			return Response{ID: req.ID, Op: req.Op, OK: false, Error: "invalid_level"}
		}
		ll := s2.LatLngFromDegrees(req.LatDeg, req.LngDeg)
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
