// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
package main

import (
	"bufio"
	"fmt"
	"github.com/golang/geo/s2"
	"os"
	"time"
)

func main() {
	start := time.Now()
	inputs := make([][2]float64, 0, 100000)
	outputs := make([]uint64, 100000)
	for i := 0; i < 100000; i++ {
		inputs = append(inputs, [2]float64{float64(i%170) - 85, float64(i%350) - 175})
	}
	initUs := float64(time.Since(start).Nanoseconds()) / 1000
	start = time.Now()
	for i, p := range inputs {
		outputs[i] = uint64(s2.CellIDFromLatLng(s2.LatLngFromDegrees(p[0], p[1])))
	}
	loopUs := float64(time.Since(start).Nanoseconds()) / 1000
	w := bufio.NewWriter(os.Stdout)
	fmt.Fprintln(w, "timing", initUs, loopUs)
	for _, id := range outputs {
		fmt.Fprintln(w, id)
	}
	w.Flush()
}
