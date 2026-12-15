// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
export const initialView = Object.freeze({ x: 499.6, y: 249.8, w: 0.8, h: 0.4 });
export const formatSingle = ms => ms < 0.1 ? "<0.1 ms" : `${ms.toFixed(1)} ms`;
export const formatBenchmark = ({median, min, max}) => `${(median * 1000).toFixed(1)} [${(min * 1000).toFixed(1)}–${(max * 1000).toFixed(1)}] µs/query`;
export class BenchmarkController {
  constructor() { this.version = 0; }
  invalidate() { this.version++; }
}
export function summarize(values) {
  const sorted = [...values].sort((a, b) => a - b), n = sorted.length;
  if (!n) throw Error("No benchmark samples");
  return { median: (sorted[Math.floor((n - 1) / 2)] + sorted[Math.floor(n / 2)]) / 2, min: sorted[0], max: sorted[n - 1] };
}
export async function runBenchmark({ moon, go, args, controller = new BenchmarkController(), warmup = 20, rounds = 6, iterations = 200, yieldControl = () => new Promise(resolve => setTimeout(resolve, 0)), onProgress = () => {} }) {
  if (rounds < 6 || rounds * iterations < 1000) throw Error("Benchmark requires at least 6 rounds and 1000 calls per engine");
  const version = controller.version, check = () => { if (version !== controller.version) throw Error("Benchmark cancelled"); };
  const call = fn => { const result = JSON.parse(fn(...args)); if (result.error) throw Error(result.error); if (!Array.isArray(result.hits)) throw Error("Invalid query result"); return result; };
  for (let i = 0; i < warmup; i++) { check(); call(moon); call(go); }
  const samples = [[], []], fns = [moon, go]; let last = [];
  for (let round = 0; round < rounds; round++) {
    for (const engine of round % 2 ? [1, 0] : [0, 1]) {
      let elapsed = 0;
      for (let start = 0; start < iterations; start += 25) {
        check(); const t = performance.now();
        for (let i = start; i < Math.min(iterations, start + 25); i++) last[engine] = call(fns[engine]);
        elapsed += performance.now() - t;
        await yieldControl();
      }
      samples[engine].push(elapsed / iterations);
    }
    check(); onProgress(round + 1, rounds);
  }
  check();
  const ids = r => r.hits.map(h => h.index).sort((a, b) => a - b);
  return { moon: summarize(samples[0]), go: summarize(samples[1]), rounds, iterations: rounds * iterations, consistent: JSON.stringify(ids(last[0])) === JSON.stringify(ids(last[1])) };
}
