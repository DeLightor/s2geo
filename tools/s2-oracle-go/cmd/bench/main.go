// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
package main

import (
	"fmt"
	"github.com/golang/geo/s1"
	"github.com/golang/geo/s2"
	"os"
)

func main() {
	kind := os.Args[1]
	n := 100000
	if kind == "normalize" || kind == "set_ops" {
		n = 10000
	}
	if kind == "cover_cap" || kind == "cover_rect" {
		n = 1000
	}
	ll := s2.LatLngFromDegrees(37.7, -122.4)
	id := s2.CellIDFromLatLng(ll)
	parent := id.Parent(12)
	neighbors := parent.EdgeNeighbors()
	ids := s2.CellUnion{parent, neighbors[0], neighbors[1], parent, id}
	a := append(s2.CellUnion(nil), ids...)
	a.Normalize()
	b := s2.CellUnion{neighbors[1], neighbors[2], id}
	b.Normalize()
	cap := s2.CapFromCenterAngle(s2.PointFromLatLng(s2.LatLngFromDegrees(0, 0)), s1.Angle(3)*s1.Degree)
	rect := s2.RectFromCenterSize(ll, s2.LatLngFromDegrees(6, 8))
	coverer := &s2.RegionCoverer{MinLevel: 0, MaxLevel: 12, LevelMod: 1, MaxCells: 16}
	var sum uint64
	for i := 0; i < n; i++ {
		switch kind {
		case "latlng":
			p := s2.LatLngFromDegrees(float64(i%170)-85, float64(i%350)-175)
			sum ^= uint64(s2.CellIDFromLatLng(p))
		case "token_parent_neighbors":
			p := parent
			if i%2 != 0 {
				p = neighbors[0]
			}
			parsed := s2.CellIDFromToken(p.ToToken())
			sum ^= uint64(parsed.Parent(8).EdgeNeighbors()[i%4])
		case "normalize":
			x := append(s2.CellUnion(nil), ids...)
			x.Normalize()
			sum += uint64(len(x))
		case "set_ops":
			sum += uint64(len(s2.CellUnionFromDifference(a, b)) + len(s2.CellUnionFromIntersection(a, b)))
		case "cover_cap":
			sum += uint64(len(coverer.Covering(cap)))
		case "cover_rect":
			sum += uint64(len(coverer.Covering(rect)))
		default:
			panic("unknown benchmark")
		}
	}
	fmt.Println(kind, n, sum)
}
