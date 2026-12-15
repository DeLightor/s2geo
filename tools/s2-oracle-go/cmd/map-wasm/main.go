// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
//go:build js && wasm

package main

import (
	"encoding/json"
	"math"
	"sort"
	"syscall/js"

	"github.com/golang/geo/s1"
	"github.com/golang/geo/s2"
)

const earth = 6371010.0

type entry struct {
	cell     s2.CellID
	lat, lon float64
	index    int
}
type hit struct {
	Index    int     `json:"index"`
	Distance float64 `json:"distance_m"`
}
type cellInfo struct {
	Token string `json:"token"`
}

var index []entry

func encode(v any) string {
	b, err := json.Marshal(v)
	if err != nil {
		return `{"error":"encoding failed"}`
	}
	return string(b)
}
func valid(lat, lon float64) bool {
	return !math.IsNaN(lat) && !math.IsInf(lat, 0) && !math.IsNaN(lon) && !math.IsInf(lon, 0) && lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180
}
func vector(lat, lon float64) (float64, float64, float64) {
	lat *= math.Pi / 180
	lon *= math.Pi / 180
	return math.Cos(lat) * math.Cos(lon), math.Cos(lat) * math.Sin(lon), math.Sin(lat)
}
func indexPois(_ js.Value, args []js.Value) any {
	if len(args) != 1 || !js.Global().Get("Array").Call("isArray", args[0]).Bool() || args[0].Length() == 0 || args[0].Length()%2 != 0 {
		return `{"error":"Expected coordinate pairs"}`
	}
	coords := args[0]
	entries := make([]entry, coords.Length()/2)
	for i := range entries {
		if coords.Index(i*2).Type() != js.TypeNumber || coords.Index(i*2+1).Type() != js.TypeNumber {
			return `{"error":"Invalid coordinates"}`
		}
		lat, lon := coords.Index(i*2).Float(), coords.Index(i*2+1).Float()
		if !valid(lat, lon) {
			return `{"error":"Invalid coordinates"}`
		}
		entries[i] = entry{s2.CellIDFromLatLng(s2.LatLngFromDegrees(lat, lon)), lat, lon, i}
	}
	sort.Slice(entries, func(i, j int) bool { return entries[i].cell < entries[j].cell })
	index = entries
	return encode(map[string]any{"count": len(index)})
}
func queryPois(_ js.Value, args []js.Value) any {
	if len(args) != 3 || args[0].Type() != js.TypeNumber || args[1].Type() != js.TypeNumber || args[2].Type() != js.TypeNumber {
		return `{"error":"Invalid query"}`
	}
	lat, lon, r := args[0].Float(), args[1].Float(), args[2].Float()
	if !valid(lat, lon) || math.IsNaN(r) || math.IsInf(r, 0) || r < 0 || r > 20000000 {
		return `{"error":"Invalid query"}`
	}
	cap := s2.CapFromCenterAngle(s2.PointFromLatLng(s2.LatLngFromDegrees(lat, lon)), s1.Angle((r+math.Max(1, r*.001))/earth))
	cover := s2.RegionCoverer{MinLevel: 0, MaxLevel: 20, LevelMod: 1, MaxCells: 8}
	cells := cover.Covering(cap)
	infos := make([]cellInfo, 0, len(cells))
	candidates := []int{}
	hits := []hit{}
	x, y, z := vector(lat, lon)
	for _, cell := range cells {
		infos = append(infos, cellInfo{cell.ToToken()})
		i := sort.Search(len(index), func(i int) bool { return index[i].cell >= cell.RangeMin() })
		for ; i < len(index) && index[i].cell <= cell.RangeMax(); i++ {
			p := index[i]
			candidates = append(candidates, p.index)
			a, b, c := vector(p.lat, p.lon)
			dx, dy, dz := y*c-z*b, z*a-x*c, x*b-y*a
			d := earth * math.Atan2(math.Sqrt(dx*dx+dy*dy+dz*dz), x*a+y*b+z*c)
			if d <= r {
				hits = append(hits, hit{p.index, d})
			}
		}
	}
	return encode(map[string]any{"cells": infos, "candidates": candidates, "hits": hits, "false_positives": len(candidates) - len(hits)})
}
func main() {
	js.Global().Set("go_index_pois", js.FuncOf(indexPois))
	js.Global().Set("go_query_pois", js.FuncOf(queryPois))
	select {}
}
