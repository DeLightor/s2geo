// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
import assert from "node:assert/strict";
import { point, rectangle, radius_search, index_pois, query_pois } from "../../_build/map-demo/bridge.mjs";
import { parseJSONL } from "./poi-data.mjs";
import { readFileSync } from "node:fs";
import { createHash, webcrypto } from "node:crypto";
import { createRequire } from "node:module";
globalThis.crypto ??= webcrypto;
createRequire(import.meta.url)("../../_build/map-demo/wasm_exec.js");
const go = new Go();
const wasm = await WebAssembly.instantiate(readFileSync(new URL("../../_build/map-demo/go-s2.wasm", import.meta.url)), go.importObject);
go.run(wasm.instance);
assert.equal(typeof globalThis.go_index_pois, "function");
assert.equal(typeof globalThis.go_query_pois, "function");

const p = JSON.parse(point(0, 0, 8));
assert.ok(p.leaf);
assert.equal(p.leaf.token, "1000000000000001");
assert.equal(p.parent.level, 8);
assert.equal(p.neighbors.length, 4);
assert.equal(p.parent.vertices.length, 4);
assert.equal(JSON.parse(point(0, 0, 12)).parent.level, 12);
assert.equal(JSON.parse(point(0, 0, 0)).parent.level, 0);
assert.equal(JSON.parse(point(0, 0, 30)).parent.level, 30);
assert.ok(JSON.parse(point(91, 0, 8)).error);
assert.ok(JSON.parse(point(0, 0, 31)).error);
const rect = JSON.parse(rectangle(-20, 170, 20, -170, 0, 8, 12));
assert.equal(rect.valid, true);
assert.equal(rect.crosses_dateline, true);
assert.ok(rect.cells.length > 0);
assert.ok(JSON.parse(rectangle(20, 170, -20, -170, 0, 8, 12)).error);
const cap = JSON.parse(radius_search(0, 0, 5000, 0, 15, 12));
assert.equal(cap.valid, true);
assert.ok(cap.cells.length > 0);
assert.ok(cap.points.some(x => x.hit && x.lat === 0 && x.lng === 0));
assert.ok(cap.points.every(x => !x.hit || x.candidate));
assert.equal(cap.missed, 0);
const fiji = JSON.parse(radius_search(-17, 179.8, 50000, 0, 15, 12));
assert.equal(fiji.missed, 0);
assert.ok(fiji.points.some(x => x.hit && x.lng < -179));
assert.ok(JSON.parse(radius_search(0, 0, -1, 0, 15, 12)).error);
console.log("PASS: compiled s2geo JS point, level, dateline and radius search");

const lines = [
  { id: "a", name: "A", category: "test", subtype: "one", lat: 0, lon: 0 },
  { id: "b", name: "B", category: "test", subtype: "two", lat: 10, lon: 10 },
].map(x => JSON.stringify(x)).join("\n");
const records = parseJSONL(lines);
assert.equal(records.length, 2);
assert.throws(() => parseJSONL(""));
assert.throws(() => parseJSONL("{"));
assert.throws(() => parseJSONL(JSON.stringify({ ...records[0], lat: 91 })));
assert.throws(() => parseJSONL(JSON.stringify({ ...records[0], lon: null })));
assert.equal(JSON.parse(index_pois(records.flatMap(x => [x.lat, x.lon]))).count, 2);
assert.equal(JSON.parse(go_index_pois(records.flatMap(x => [x.lat, x.lon]))).count, 2);
assert.ok(JSON.parse(go_index_pois([91, 0])).error);
const sameHits = (a, b) => assert.deepEqual(a.hits.map(h => h.index).sort((x,y) => x-y), b.hits.map(h => h.index).sort((x,y) => x-y));
let found = JSON.parse(query_pois(0, 0, 500));
assert.equal(found.hits.length, 1);
assert.equal(found.hits[0].index, 0);
assert.ok(found.candidates.includes(0));
sameHits(found, JSON.parse(go_query_pois(0, 0, 500)));
found = JSON.parse(query_pois(-40, 0, 500));
assert.equal(found.hits.length, 0);
sameHits(found, JSON.parse(go_query_pois(-40, 0, 500)));
assert.equal(JSON.parse(go_query_pois(0, 0, -1)).error, "Invalid query");
const syntheticCoords = [[0,0],[0.01,0.01],[-0.02,0.03],[0.2,-0.2],[1,1],[37.77,-122.42],[37.78,-122.4],[40.71,-74],[51.5,-0.12],[35.68,139.69],[-33.86,151.21],[24,118],[-17,179.8],[-17,-179.8],[-16.99,179.81],[48.86,2.35],[19.43,-99.13],[64.15,-21.94],[-23.55,-46.63],[28.61,77.2]].flat();
assert.equal(JSON.parse(index_pois(syntheticCoords)).count, 20);
assert.equal(JSON.parse(go_index_pois(syntheticCoords)).count, 20);
for (const [lat, lon, radius] of [[0,0,500], [0,0,5000], [-17,179.8,50000], [-40,0,500]]) sameHits(JSON.parse(query_pois(lat, lon, radius)), JSON.parse(go_query_pois(lat, lon, radius)));
const datelineCoords = [-17, 179.8, -17, -179.8, 0, 0];
assert.equal(JSON.parse(index_pois(datelineCoords)).count, 3);
assert.equal(JSON.parse(go_index_pois(datelineCoords)).count, 3);
const moonDateline = JSON.parse(query_pois(-17, 179.8, 50000));
const goDateline = JSON.parse(go_query_pois(-17, 179.8, 50000));
sameHits(moonDateline, goDateline);
assert.equal(moonDateline.hits.length, 2);
console.log("PASS: local JSONL validation and indexed MoonBit / Go search");

const paths = ["S2GEO_M8_POI_JSONL", "S2GEO_M8_QUERY_SET", "S2GEO_M8_TRUTH"].map(k => process.env[k]);
if (paths.some(Boolean)) {
  assert.ok(paths.every(Boolean), "All three M8 input variables are required together");
  const sha = b => createHash("sha256").update(b).digest("hex");
  const [raw, queryRaw, truthRaw] = paths.map(p => readFileSync(p));
  assert.equal(sha(raw), "ed97300e15168079c561706b0473a373a9254a3bb111f3cf152d094a7a04d1b8");
  assert.equal(sha(queryRaw), "c9c4cdd29c93c722230e3aa954cd5f5cdc7b1717a7ccf31730e7622425e5c4a7");
  assert.equal(sha(truthRaw), "3246744776a88f4c103b3a6933b7aaf79266cebc163fdc17e83f3751db10a227");
  const pois = parseJSONL(raw.toString("utf8"));
  assert.equal(pois.length, 4868);
  assert.equal(JSON.parse(index_pois(pois.flatMap(p => [p.lat, p.lon]))).count, pois.length);
  assert.equal(JSON.parse(go_index_pois(pois.flatMap(p => [p.lat, p.lon]))).count, pois.length);
  const query = JSON.parse(queryRaw), truth = JSON.parse(truthRaw);
  const vec = (lat, lon) => { const p = lat * Math.PI / 180, l = lon * Math.PI / 180; return [Math.cos(p)*Math.cos(l), Math.cos(p)*Math.sin(l), Math.sin(p)]; };
  const vs = pois.map(p => vec(p.lat, p.lon));
  let q = 0;
  for (const center of query.centers) for (const radius of query.radii_m) {
    const r = JSON.parse(query_pois(center.lat, center.lon, radius));
    assert.ifError(r.error);
    const g = JSON.parse(go_query_pois(center.lat, center.lon, radius));
    assert.ifError(g.error);
    sameHits(r, g);
    const a = vec(center.lat, center.lon);
    const expected = vs.flatMap((b, i) => {
      const x = a[1]*b[2]-a[2]*b[1], y = a[2]*b[0]-a[0]*b[2], z = a[0]*b[1]-a[1]*b[0];
      const metres = 6371010 * Math.atan2(Math.hypot(x,y,z), a[0]*b[0]+a[1]*b[1]+a[2]*b[2]);
      return metres <= radius ? [i] : [];
    });
    const candidates = new Set(r.candidates), hits = new Set(r.hits.map(h => h.index));
    assert.equal(candidates.size, r.candidates.length);
    assert.equal(hits.size, r.hits.length);
    for (const i of expected) { assert.ok(candidates.has(i), `candidate miss ${q}`); assert.ok(hits.has(i), `result miss ${q}`); assert.ok(g.candidates.includes(i), `Go candidate miss ${q}`); assert.ok(g.hits.some(h => h.index === i), `Go result miss ${q}`); }
    assert.equal(hits.size, expected.length);
    const digest = sha([...hits].map(i => pois[i].id).sort().map(id => id + "\n").join(""));
    assert.equal(hits.size, truth.queries[q].count);
    assert.equal(digest, truth.queries[q].ids_sha256);
    q++;
  }
  assert.equal(q, 30);
  console.log("PASS: M8 MoonBit JS and Go Wasm 30/30 count and ID SHA; zero candidate and result misses");
}

// Benchmark protocol: actual bridge calls parse JSON and retain equivalent hit IDs.
const { runBenchmark, summarize, BenchmarkController, initialView, formatSingle, formatBenchmark } = await import("./bench.mjs");
assert.deepEqual(initialView, { x: 499.6, y: 249.8, w: 0.8, h: 0.4 });
const pageSource = readFileSync(new URL("./index.html", import.meta.url), "utf8");
const appSource = readFileSync(new URL("./app.js", import.meta.url), "utf8");
assert.match(pageSource, /class="active" type="button" data-mode="radius"/);
assert.match(pageSource, /id="radius"[^>]*value="5000"/);
assert.match(appSource, /lat: 0, lng: 0, mode: "radius"/);
assert.match(appSource, /view: \{\.\.\.initialView\}/);
assert.match(appSource, /applyView\(\); render\(\);\s*$/);
assert.equal(formatSingle(0.02), "<0.1 ms");
assert.equal(formatSingle(0.14), "0.1 ms");
assert.equal(formatBenchmark({median: 0.1632, min: 0.1627, max: 0.1698}), "163.2 [162.7–169.8] µs/query");
assert.deepEqual(summarize([4, 1, 3, 2]), { median: 2.5, min: 1, max: 4 });
const order = [];
const benchmark = await runBenchmark({ moon: (...a) => { order.push("moon"); return query_pois(...a); }, go: (...a) => { order.push("go"); return go_query_pois(...a); }, args: [-17, 179.8, 50000], warmup: 0, rounds: 6, iterations: 200, yieldControl: async () => {} });
assert.equal(benchmark.iterations, 1200);
assert.deepEqual(Array.from({length: 12}, (_, i) => order[i * 200]), ["moon", "go", "go", "moon", "moon", "go", "go", "moon", "moon", "go", "go", "moon"]);
assert.equal(benchmark.consistent, true);
const controller = new BenchmarkController();
await assert.rejects(runBenchmark({ moon: () => '{', go: () => '{}', args: [], controller, yieldControl: async () => {} }));
const pending = runBenchmark({ moon: query_pois, go: go_query_pois, args: [-17, 179.8, 50000], controller, yieldControl: async () => controller.invalidate() });
await assert.rejects(pending, /cancel/i);
assert.equal((await runBenchmark({ moon: query_pois, go: go_query_pois, args: [-17, 179.8, 50000], controller, yieldControl: async () => {} })).consistent, true);
console.log("PASS: benchmark order, 1200 parsed calls per engine, statistics, cancellation and recovery");
