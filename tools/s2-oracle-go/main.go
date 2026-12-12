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
	"github.com/golang/geo/s1"
	"github.com/golang/geo/s2"
)

// Request represents a JSONL v1 differential oracle query.
type Request struct {
	ID                 string   `json:"id,omitempty"`
	Op                 string   `json:"op"`
	LatF64Hex          string   `json:"lat_f64_hex"`
	LngF64Hex          string   `json:"lng_f64_hex"`
	Level              int      `json:"level"`
	MinLevel           int      `json:"min_level"`
	MaxLevel           int      `json:"max_level"`
	LevelMod           int      `json:"level_mod"`
	MaxCells           int      `json:"max_cells"`
	CellIDHex          string   `json:"cell_id_hex"`
	OtherIDHex         string   `json:"other_id_hex"`
	Token              string   `json:"token"`
	Face               int      `json:"face"`
	PosHex             string   `json:"pos_hex"`
	MaxOutput          int      `json:"max_output"`
	I                  int      `json:"i"`
	J                  int      `json:"j"`
	XF64Hex            string   `json:"x_f64_hex"`
	YF64Hex            string   `json:"y_f64_hex"`
	ZF64Hex            string   `json:"z_f64_hex"`
	OtherXF64Hex       string   `json:"other_x_f64_hex"`
	OtherYF64Hex       string   `json:"other_y_f64_hex"`
	OtherZF64Hex       string   `json:"other_z_f64_hex"`
	HeightF64Hex       string   `json:"height_f64_hex"`
	OtherHeightF64Hex  string   `json:"other_height_f64_hex"`
	CellIDsHex         []string `json:"cell_ids_hex"`
	OtherIDsHex        []string `json:"other_ids_hex"`
	LatSizeF64Hex      string   `json:"lat_size_f64_hex"`
	LngSizeF64Hex      string   `json:"lng_size_f64_hex"`
	OtherLatF64Hex     string   `json:"other_lat_f64_hex"`
	OtherLngF64Hex     string   `json:"other_lng_f64_hex"`
	OtherLatSizeF64Hex string   `json:"other_lat_size_f64_hex"`
	OtherLngSizeF64Hex string   `json:"other_lng_size_f64_hex"`
}

// Response represents a JSONL v1 differential oracle result using lossless 16-char hex
// for 64-bit CellIDs and IEEE-754 float64 bit patterns.
type Response struct {
	ID                    string      `json:"id,omitempty"`
	Op                    string      `json:"op"`
	OK                    bool        `json:"ok"`
	Error                 string      `json:"error,omitempty"`
	CellIDHex             string      `json:"cell_id_hex,omitempty"`
	Token                 string      `json:"token,omitempty"`
	Face                  int         `json:"face"`
	Orientation           int         `json:"orientation"`
	Level                 int         `json:"level"`
	LatF64Hex             string      `json:"lat_f64_hex,omitempty"`
	LngF64Hex             string      `json:"lng_f64_hex,omitempty"`
	XF64Hex               string      `json:"x_f64_hex,omitempty"`
	YF64Hex               string      `json:"y_f64_hex,omitempty"`
	ZF64Hex               string      `json:"z_f64_hex,omitempty"`
	RangeMinHex           string      `json:"range_min_hex,omitempty"`
	RangeMaxHex           string      `json:"range_max_hex,omitempty"`
	ChildrenHex           []string    `json:"children_hex,omitempty"`
	EdgeNeighborsHex      []string    `json:"edge_neighbors_hex,omitempty"`
	NeighborsHex          []string    `json:"neighbors_hex,omitempty"`
	Contains              bool        `json:"contains"`
	Intersects            bool        `json:"intersects"`
	ContainsPoint         bool        `json:"contains_point"`
	VerticesHex           [][3]string `json:"vertices_hex,omitempty"`
	ExactAreaHex          string      `json:"exact_area_hex,omitempty"`
	ApproxAreaHex         string      `json:"approx_area_hex,omitempty"`
	AverageAreaHex        string      `json:"average_area_hex,omitempty"`
	HeightF64Hex          string      `json:"height_f64_hex,omitempty"`
	RadiusF64Hex          string      `json:"radius_f64_hex,omitempty"`
	AreaF64Hex            string      `json:"area_f64_hex,omitempty"`
	IsEmpty               bool        `json:"is_empty"`
	IsFull                bool        `json:"is_full"`
	IsValid               bool        `json:"is_valid"`
	ContainsCell          bool        `json:"contains_cell"`
	IntersectsCell        bool        `json:"intersects_cell"`
	CellIDsHex            []string    `json:"cell_ids_hex"`
	UnionIDsHex           []string    `json:"union_ids_hex"`
	IntersectionIDsHex    []string    `json:"intersection_ids_hex"`
	DifferenceIDsHex      []string    `json:"difference_ids_hex"`
	IsPoint               bool        `json:"is_point"`
	ContainsLatLng        bool        `json:"contains_latlng"`
	RectBoundsHex         []string    `json:"rect_bounds_hex"`
	CapBoundsHex          []string    `json:"cap_bounds_hex"`
	VerticesLatLngHex     [][2]string `json:"vertices_latlng_hex,omitempty"`
	DenormalizedHex       []string    `json:"denormalized_hex"`
	RectCenterSizeHex     []string    `json:"rect_center_size_hex,omitempty"`
	RectCapHex            []string    `json:"rect_cap_hex,omitempty"`
	PointRectHex          []string    `json:"point_rect_hex,omitempty"`
	AddedCapHex           []string    `json:"added_cap_hex,omitempty"`
	UnionCapHex           []string    `json:"union_cap_hex,omitempty"`
	CapRectHex            []string    `json:"cap_rect_hex,omitempty"`
	AngleCapHex           []string    `json:"angle_cap_hex,omitempty"`
	AreaCapHex            []string    `json:"area_cap_hex,omitempty"`
	CentroidSumsHex       []string    `json:"centroid_sums_hex,omitempty"`
	CentroidAbsSumsHex    []string    `json:"centroid_abs_sums_hex,omitempty"`
	UnionBoundsHex        []string    `json:"union_bounds_hex"`
	IntersectionBoundsHex []string    `json:"intersection_bounds_hex"`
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

func unionHex(ids s2.CellUnion) []string {
	result := make([]string, 0, len(ids))
	for _, id := range ids {
		result = append(result, cellHex(id))
	}
	return result
}

func rectHex(rect s2.Rect) []string {
	return []string{f64Hex(rect.Lat.Lo), f64Hex(rect.Lat.Hi), f64Hex(rect.Lng.Lo), f64Hex(rect.Lng.Hi)}
}

func capHex(cap s2.Cap) []string {
	center := cap.Center()
	return []string{f64Hex(center.X), f64Hex(center.Y), f64Hex(center.Z), f64Hex(cap.Height())}
}

// centroidTerms describes the normalized union using the same weighted centers
// as CapBound. Hex sums let callers handle zero denominators without JSON Inf.
func centroidTerms(ids s2.CellUnion) ([]string, []string) {
	var sums, absSums [3]float64
	for _, id := range ids {
		p := id.Point()
		area := s2.AvgAreaMetric.Value(id.Level())
		for axis, v := range [3]float64{p.X, p.Y, p.Z} {
			term := v * area
			sums[axis] += term
			absSums[axis] += math.Abs(term)
		}
	}
	return []string{f64Hex(sums[0]), f64Hex(sums[1]), f64Hex(sums[2])}, []string{f64Hex(absSums[0]), f64Hex(absSums[1]), f64Hex(absSums[2])}
}

func handleRequest(req Request) Response {
	switch req.Op {
	case "cover_cap", "cover_rect":
		if req.MinLevel < 0 || req.MaxLevel > 30 || req.MinLevel > req.MaxLevel || req.LevelMod < 1 || req.LevelMod > 3 || req.MaxCells < 1 {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_cover_options"}
		}
		// The reference process has a bounded input domain; it is not the
		// production coverer and must not enumerate an enormous minimum level.
		if req.MinLevel > 6 || req.MaxCells > 10000 {
			return Response{ID: req.ID, Op: req.Op, Error: "resource_limit"}
		}
		fields := []string{req.XF64Hex, req.YF64Hex, req.ZF64Hex, req.HeightF64Hex}
		if req.Op == "cover_rect" {
			fields = []string{req.LatF64Hex, req.LngF64Hex, req.LatSizeF64Hex, req.LngSizeF64Hex}
		}
		values := make([]float64, 4)
		for i, field := range fields {
			value, ok := parseF64Hex(field)
			if !ok || math.IsNaN(value) || math.IsInf(value, 0) {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_coordinate"}
			}
			values[i] = value
		}
		var region s2.Region
		if req.Op == "cover_cap" {
			center := s2.Point{Vector: r3.Vector{X: values[0], Y: values[1], Z: values[2]}}
			if !center.IsUnit() {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_point"}
			}
			region = s2.CapFromCenterHeight(center, values[3])
		} else {
			if math.Abs(values[0]) > 90 || math.Abs(values[1]) > 180 {
				return Response{ID: req.ID, Op: req.Op, Error: "coordinate_out_of_range"}
			}
			region = s2.RectFromCenterSize(s2.LatLngFromDegrees(values[0], values[1]), s2.LatLngFromDegrees(values[2], values[3]))
		}
		coverer := s2.RegionCoverer{MinLevel: req.MinLevel, MaxLevel: req.MaxLevel, LevelMod: req.LevelMod, MaxCells: req.MaxCells}
		return Response{ID: req.ID, Op: req.Op, OK: true, CellIDsHex: unionHex(coverer.Covering(region))}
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
	case "rect_geometry":
		values := make([]float64, 11)
		for index, field := range []string{req.LatF64Hex, req.LngF64Hex, req.LatSizeF64Hex, req.LngSizeF64Hex, req.OtherLatF64Hex, req.OtherLngF64Hex, req.OtherLatSizeF64Hex, req.OtherLngSizeF64Hex, req.XF64Hex, req.YF64Hex, req.ZF64Hex} {
			value, ok := parseF64Hex(field)
			if !ok {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_f64_hex"}
			}
			if math.IsNaN(value) || math.IsInf(value, 0) {
				return Response{ID: req.ID, Op: req.Op, Error: "non_finite_coordinate"}
			}
			values[index] = value
		}
		if math.Abs(values[0]) > 90 || math.Abs(values[1]) > 180 || math.Abs(values[4]) > 90 || math.Abs(values[5]) > 180 {
			return Response{ID: req.ID, Op: req.Op, Error: "coordinate_out_of_range"}
		}
		point := s2.Point{Vector: r3.Vector{X: values[8], Y: values[9], Z: values[10]}}
		if point.X == 0 && point.Y == 0 && point.Z == 0 {
			return Response{ID: req.ID, Op: req.Op, Error: "zero_vector"}
		}
		cid, ok := parseID(req.CellIDHex)
		if !ok || !cid.IsValid() {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_cell_id_hex"}
		}
		center := s2.LatLngFromDegrees(values[0], values[1])
		otherCenter := s2.LatLngFromDegrees(values[4], values[5])
		rect := s2.RectFromCenterSize(center, s2.LatLngFromDegrees(values[2], values[3]))
		other := s2.RectFromCenterSize(otherCenter, s2.LatLngFromDegrees(values[6], values[7]))
		return Response{RectCenterSizeHex: []string{f64Hex(rect.Center().Lat.Degrees()), f64Hex(rect.Center().Lng.Degrees()), f64Hex(rect.Size().Lat.Degrees()), f64Hex(rect.Size().Lng.Degrees())}, RectCapHex: capHex(rect.CapBound()), PointRectHex: rectHex(s2.RectFromLatLng(center)), ID: req.ID, Op: req.Op, OK: true, IsEmpty: rect.IsEmpty(), IsFull: rect.IsFull(), IsValid: rect.IsValid(), IsPoint: rect.IsPoint(), Contains: rect.Contains(other), Intersects: rect.Intersects(other), ContainsLatLng: rect.ContainsLatLng(otherCenter), ContainsPoint: rect.ContainsPoint(point), ContainsCell: rect.ContainsCell(s2.CellFromCellID(cid)), RectBoundsHex: rectHex(rect), UnionBoundsHex: rectHex(rect.Union(other)), IntersectionBoundsHex: rectHex(rect.Intersection(other)), AreaF64Hex: f64Hex(rect.Area())}
	case "cell_union":
		var first, second s2.CellUnion
		for index, list := range [][]string{req.CellIDsHex, req.OtherIDsHex} {
			for _, value := range list {
				id, ok := parseID(value)
				if !ok || !id.IsValid() {
					return Response{ID: req.ID, Op: req.Op, Error: "invalid_cell_id_hex"}
				}
				if index == 0 {
					first = append(first, id)
				} else {
					second = append(second, id)
				}
			}
		}
		probe, ok := parseID(req.CellIDHex)
		if !ok || !probe.IsValid() {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_cell_id_hex"}
		}
		first.Normalize()
		second.Normalize()
		sums, absSums := centroidTerms(first)
		denormalized := append(s2.CellUnion{}, first...)
		denormalized.Denormalize(2, 1)
		return Response{DenormalizedHex: unionHex(denormalized), ContainsPoint: first.ContainsPoint(probe.Point()), CentroidSumsHex: sums, CentroidAbsSumsHex: absSums, ID: req.ID, Op: req.Op, OK: true, IsEmpty: len(first) == 0, ContainsCell: first.ContainsCellID(probe), IntersectsCell: first.IntersectsCellID(probe), Contains: first.Contains(second), Intersects: first.Intersects(second), CellIDsHex: unionHex(first), UnionIDsHex: unionHex(s2.CellUnionFromUnion(first, second)), IntersectionIDsHex: unionHex(s2.CellUnionFromIntersection(first, second)), DifferenceIDsHex: unionHex(s2.CellUnionFromDifference(first, second)), ExactAreaHex: f64Hex(first.ExactArea()), ApproxAreaHex: f64Hex(first.ApproxArea()), AverageAreaHex: f64Hex(first.AverageArea()), RectBoundsHex: rectHex(first.RectBound()), CapBoundsHex: capHex(first.CapBound())}
	case "cap_geometry":
		values := make([]float64, 8)
		for index, field := range []string{req.XF64Hex, req.YF64Hex, req.ZF64Hex, req.OtherXF64Hex, req.OtherYF64Hex, req.OtherZF64Hex, req.HeightF64Hex, req.OtherHeightF64Hex} {
			value, ok := parseF64Hex(field)
			if !ok {
				return Response{ID: req.ID, Op: req.Op, Error: "invalid_f64_hex"}
			}
			if math.IsNaN(value) || math.IsInf(value, 0) {
				return Response{ID: req.ID, Op: req.Op, Error: "non_finite_coordinate"}
			}
			values[index] = value
		}
		center := s2.Point{Vector: r3.Vector{X: values[0], Y: values[1], Z: values[2]}}
		otherCenter := s2.Point{Vector: r3.Vector{X: values[3], Y: values[4], Z: values[5]}}
		if !center.IsUnit() || !otherCenter.IsUnit() {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_point"}
		}
		cid, ok := parseID(req.CellIDHex)
		if !ok || !cid.IsValid() {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_cell_id_hex"}
		}
		cap := s2.CapFromCenterHeight(center, values[6])
		other := s2.CapFromCenterHeight(otherCenter, values[7])
		cell := s2.CellFromCellID(cid)
		return Response{AddedCapHex: capHex(cap.AddPoint(otherCenter)), UnionCapHex: capHex(cap.Union(other)), CapRectHex: rectHex(cap.RectBound()), AngleCapHex: capHex(s2.CapFromCenterAngle(center, s1.Angle(values[6]))), AreaCapHex: capHex(s2.CapFromCenterArea(center, values[6])), ID: req.ID, Op: req.Op, OK: true, IsEmpty: cap.IsEmpty(), IsFull: cap.IsFull(), IsValid: cap.IsValid(), HeightF64Hex: f64Hex(cap.Height()), RadiusF64Hex: f64Hex(cap.Radius().Radians()), AreaF64Hex: f64Hex(cap.Area()), ContainsPoint: cap.ContainsPoint(otherCenter), Contains: cap.Contains(other), Intersects: cap.Intersects(other), ContainsCell: cap.ContainsCell(cell), IntersectsCell: cap.IntersectsCell(cell)}
	case "cell_geometry":
		cid, ok := parseID(req.CellIDHex)
		if !ok || !cid.IsValid() {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_cell_id_hex"}
		}
		other, ok := parseID(req.OtherIDHex)
		if !ok || !other.IsValid() {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_cell_id_hex"}
		}
		x, okx := parseF64Hex(req.XF64Hex)
		y, oky := parseF64Hex(req.YF64Hex)
		z, okz := parseF64Hex(req.ZF64Hex)
		if !okx || !oky || !okz {
			return Response{ID: req.ID, Op: req.Op, Error: "invalid_f64_hex"}
		}
		if math.IsNaN(x) || math.IsNaN(y) || math.IsNaN(z) || math.IsInf(x, 0) || math.IsInf(y, 0) || math.IsInf(z, 0) {
			return Response{ID: req.ID, Op: req.Op, Error: "non_finite_coordinate"}
		}
		if x == 0 && y == 0 && z == 0 {
			return Response{ID: req.ID, Op: req.Op, Error: "zero_vector"}
		}
		cell := s2.CellFromCellID(cid)
		orientation := cid.Face() & 1
		for level := 1; level <= cid.Level(); level++ {
			orientation ^= [4]int{1, 0, 0, 3}[cid.ChildPosition(level)]
		}
		point := s2.Point{Vector: r3.Vector{X: x, Y: y, Z: z}}
		resp := Response{Orientation: orientation, ID: req.ID, Op: req.Op, OK: true, CellIDHex: cellHex(cid), Face: cell.Face(), Level: cell.Level(), ContainsPoint: cell.ContainsPoint(point), Contains: cell.ContainsCell(s2.CellFromCellID(other)), Intersects: cell.IntersectsCell(s2.CellFromCellID(other)), ExactAreaHex: f64Hex(cell.ExactArea()), ApproxAreaHex: f64Hex(cell.ApproxArea()), AverageAreaHex: f64Hex(cell.AverageArea()), RectBoundsHex: rectHex(cell.RectBound()), CapBoundsHex: capHex(cell.CapBound())}
		center := cell.Center()
		resp.XF64Hex, resp.YF64Hex, resp.ZF64Hex = f64Hex(center.X), f64Hex(center.Y), f64Hex(center.Z)
		for index := range 4 {
			vertex := cell.Vertex(index)
			resp.VerticesHex = append(resp.VerticesHex, [3]string{f64Hex(vertex.X), f64Hex(vertex.Y), f64Hex(vertex.Z)})
			ll := s2.LatLngFromPoint(vertex)
			resp.VerticesLatLngHex = append(resp.VerticesLatLngHex, [2]string{f64Hex(ll.Lat.Degrees()), f64Hex(ll.Lng.Degrees())})
		}
		return resp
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
