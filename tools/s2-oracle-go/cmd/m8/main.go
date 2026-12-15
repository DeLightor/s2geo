// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
package main

import (
	"bufio"
	"fmt"
	"math"
	"os"
	"sort"
	"strconv"
	"time"

	"github.com/golang/geo/s1"
	"github.com/golang/geo/s2"
)

const earth = 6371010.0

type point struct {
	lat, lon float64
	index    int
}
type entry struct {
	cell  s2.CellID
	point point
}

func vector(p point) (float64, float64, float64) {
	lat, lon := p.lat*(math.Pi/180), p.lon*(math.Pi/180)
	return math.Cos(lat) * math.Cos(lon), math.Cos(lat) * math.Sin(lon), math.Sin(lat)
}

func distance(a, b point) float64 {
	ax, ay, az := vector(a)
	bx, by, bz := vector(b)
	x, y, z := ay*bz-az*by, az*bx-ax*bz, ax*by-ay*bx
	return earth * math.Atan2(math.Sqrt(x*x+y*y+z*z), ax*bx+ay*by+az*bz)
}

func build(points []point) []entry {
	out := make([]entry, len(points))
	for i, p := range points {
		out[i] = entry{s2.CellIDFromLatLng(s2.LatLngFromDegrees(p.lat, p.lon)), p}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].cell < out[j].cell })
	return out
}

func candidates(index []entry, center point, radius float64, maxCells int) []point {
	cap := s2.CapFromCenterAngle(s2.PointFromLatLng(s2.LatLngFromDegrees(center.lat, center.lon)), s1.Angle((radius+math.Max(1, radius*0.001))/earth))
	coverer := s2.RegionCoverer{MinLevel: 0, MaxLevel: 20, LevelMod: 1, MaxCells: maxCells}
	cells := coverer.Covering(cap)
	out := []point{}
	for _, cell := range cells {
		i := sort.Search(len(index), func(i int) bool { return index[i].cell >= cell.RangeMin() })
		for ; i < len(index) && index[i].cell <= cell.RangeMax(); i++ {
			out = append(out, index[i].point)
		}
	}
	return out
}

func nearby(points []point, center point, radius float64) []int {
	out := []int{}
	for _, p := range points {
		if distance(center, p) <= radius {
			out = append(out, p.index)
		}
	}
	return out
}

func main() {
	endToEndStart := time.Now()
	if len(os.Args) != 4+20+4868*2 {
		panic("expected mode, repetitions, max cells, ten centers, and 4868 points")
	}
	mode := os.Args[1]
	if mode != "brute" && mode != "s2" {
		panic("invalid mode")
	}
	reps, err := strconv.Atoi(os.Args[2])
	if err != nil || reps < 1 {
		panic("invalid repetitions")
	}
	maxCells, err := strconv.Atoi(os.Args[3])
	if err != nil || maxCells < 1 {
		panic("invalid max cells")
	}
	read := func(i int) float64 {
		v, err := strconv.ParseFloat(os.Args[i], 64)
		if err != nil {
			panic(err)
		}
		return v
	}
	centers := make([]point, 10)
	for i := range centers {
		centers[i] = point{read(4 + i*2), read(5 + i*2), i}
	}
	points := make([]point, 4868)
	for i := range points {
		points[i] = point{read(24 + i*2), read(25 + i*2), i}
	}
	parseUS := float64(time.Since(endToEndStart).Nanoseconds()) / 1000
	start := time.Now()
	var index []entry
	if mode == "s2" {
		index = build(points)
	}
	buildUS := float64(time.Since(start).Nanoseconds()) / 1000
	radii := []float64{500, 2000, 5000}
	type sample struct {
		q  int
		us float64
	}
	timings := []sample{}
	checksum := 0
	for round := 0; round < reps+3; round++ {
		for c, center := range centers {
			for r, radius := range radii {
				start := time.Now()
				selected := points
				if mode == "s2" {
					selected = candidates(index, center, radius, maxCells)
				}
				hits := nearby(selected, center, radius)
				elapsed := float64(time.Since(start).Nanoseconds()) / 1000
				checksum += len(hits)
				if round >= 3 {
					timings = append(timings, sample{c*3 + r, elapsed})
				}
			}
		}
	}
	endToEndUS := float64(time.Since(endToEndStart).Nanoseconds()) / 1000
	w := bufio.NewWriter(os.Stdout)
	fmt.Fprintln(w, "B", buildUS, checksum, parseUS, endToEndUS)
	for _, t := range timings {
		fmt.Fprintln(w, "T", t.q, t.us)
	}
	for c, center := range centers {
		for r, radius := range radii {
			q := c*3 + r
			selected := points
			if mode == "s2" {
				selected = candidates(index, center, radius, maxCells)
			}
			for _, p := range selected {
				if mode == "s2" {
					fmt.Fprintln(w, "C", q, p.index)
				}
				d := distance(center, p)
				fmt.Fprintln(w, "D", q, p.index, d)
				if d <= radius {
					fmt.Fprintln(w, "M", q, p.index, d)
				}
			}
		}
	}
	if err := w.Flush(); err != nil {
		panic(err)
	}
}
