// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
import { point, rectangle, index_pois, query_pois } from "../../_build/map-demo/bridge.mjs";
import { parseJSONL } from "./poi-data.mjs";
import { runBenchmark, BenchmarkController, initialView, formatSingle, formatBenchmark } from "./bench.mjs";

const go = new Go();
const wasm = await WebAssembly.instantiateStreaming(fetch("../../_build/map-demo/go-s2.wasm"), go.importObject);
go.run(wasm.instance);

const $ = id => document.getElementById(id);
const svgNS = "http://www.w3.org/2000/svg";
const syntheticCoords = [[0,0],[0.01,0.01],[-0.02,0.03],[0.2,-0.2],[1,1],[37.77,-122.42],[37.78,-122.4],[40.71,-74],[51.5,-0.12],[35.68,139.69],[-33.86,151.21],[24,118],[-17,179.8],[-17,-179.8],[-16.99,179.81],[48.86,2.35],[19.43,-99.13],[64.15,-21.94],[-23.55,-46.63],[28.61,77.2]];
const synthetic = syntheticCoords.map(([lat, lon], i) => ({id:`synthetic-${i}`, name:`Synthetic ${i+1}`, category:"synthetic", subtype:"point", lat, lon}));
const state = { lat: 0, lng: 0, mode: "radius", records: synthetic, external: false, view: {...initialView}, loadError: "" };
index_pois(synthetic.flatMap(p => [p.lat, p.lon]));
go_index_pois(synthetic.flatMap(p => [p.lat, p.lon]));
const benchmarkController = new BenchmarkController();
function invalidateBenchmark() { benchmarkController.invalidate(); $("benchmark-output").textContent = ""; }
const styles = {
  land: { fill: "#e5ebd9", stroke: "#91b2a4", "stroke-width": "1.3" },
  selected: { fill: "#e5925b", "fill-opacity": ".36", stroke: "#ba4e27", "stroke-width": "1.7" },
  neighbor: { fill: "#94ada0", "fill-opacity": ".24", stroke: "#6b857d", "stroke-width": ".9" },
  cover: { fill: "#087b75", "fill-opacity": ".14", stroke: "#007d76", "stroke-width": "1.4" },
  viewport: { fill: "none", stroke: "#cf693d", "stroke-width": "2", "stroke-dasharray": "6 4" },
  circle: { fill: "#397fa5", "fill-opacity": ".09", stroke: "#2e7095", "stroke-width": "2" },
};
// Hand-drawn, intentionally schematic shapes; not derived from a map dataset.
const coasts = [
  [[-168,70],[-145,71],[-130,60],[-124,49],[-115,32],[-100,25],[-81,27],[-80,34],[-66,45],[-60,57],[-85,72],[-115,75]],
  [[-82,12],[-70,9],[-51,5],[-35,-8],[-48,-27],[-55,-55],[-72,-48],[-78,-25]],
  [[-58,82],[-22,80],[-18,70],[-41,59],[-52,63]],
  [[-12,36],[-10,56],[5,71],[36,71],[54,60],[85,72],[145,67],[172,60],[150,46],[120,31],[103,8],[80,8],[64,25],[43,30],[27,40],[12,37]],
  [[-17,36],[11,37],[33,30],[48,12],[42,-12],[29,-35],[15,-35],[-2,-7],[-17,14]],
  [[113,-11],[154,-10],[155,-28],[134,-39],[115,-33]],
  [[-180,-73],[-120,-71],[-60,-75],[0,-71],[60,-74],[120,-71],[180,-73],[180,-90],[-180,-90]],
];

function node(name, attrs = {}, parent = $("map")) {
  const el = document.createElementNS(svgNS, name);
  for (const [key, value] of Object.entries(attrs)) el.setAttribute(key, value);
  parent.appendChild(el);
  return el;
}
function xy(lng, lat) { return [(lng + 180) * 1000 / 360, (90 - lat) * 500 / 180]; }
function unwrap(points) {
  const out = [];
  for (const [lng, lat] of points) {
    let x = lng;
    if (out.length) {
      while (x - out[out.length - 1][0] > 180) x -= 360;
      while (x - out[out.length - 1][0] < -180) x += 360;
    }
    out.push([x, lat]);
  }
  return out;
}
function clip(points, boundary, lower) {
  if (!points.length) return [];
  const result = [];
  let previous = points[points.length - 1];
  let prevIn = lower ? previous[0] >= boundary : previous[0] <= boundary;
  for (const current of points) {
    const inside = lower ? current[0] >= boundary : current[0] <= boundary;
    if (inside !== prevIn) {
      const t = (boundary - previous[0]) / (current[0] - previous[0]);
      result.push([boundary, previous[1] + t * (current[1] - previous[1])]);
    }
    if (inside) result.push(current);
    previous = current; prevIn = inside;
  }
  return result;
}
function polygon(points, style) {
  const unwrapped = unwrap(points);
  for (const shift of [-720, -360, 0, 360, 720]) {
    const moved = unwrapped.map(([x, y]) => [x + shift, y]);
    const piece = clip(clip(moved, -180, true), 180, false);
    if (piece.length < 3) continue;
    const coords = piece.map(([lng, lat]) => xy(lng, lat).join(",")).join(" ");
    node("polygon", { points: coords, ...style, "vector-effect": "non-scaling-stroke" });
  }
}
function cell(cellData, style) {
  polygon(cellData.vertices.map(([lat, lng]) => [lng, lat]), style);
}
function cross(lng, lat) {
  const [x, y] = xy(lng, lat);
  const k = state.view.w / 1000;
  node("circle", { cx: x, cy: y, r: 6*k, fill: "#f8f6e9", stroke: "#b44b2b", "stroke-width": "2", "vector-effect":"non-scaling-stroke" });
  node("path", { d: `M${x-9*k},${y}h${18*k} M${x},${y-9*k}v${18*k}`, stroke: "#b44b2b", "stroke-width": "1", "vector-effect":"non-scaling-stroke" });
}
function background() {
  const map = $("map"); map.replaceChildren();
  node("rect", { x: 0, y: 0, width: 1000, height: 500, fill: "#c9e2d8" });
  const desiredDegrees = state.view.w * 360 / 1000 / 8;
  const power = 10 ** Math.floor(Math.log10(desiredDegrees));
  const step = [1,2,5,10].map(n => n*power).find(n => n >= desiredDegrees);
  const v=state.view, west=Math.max(-180,v.x/1000*360-180), east=Math.min(180,(v.x+v.w)/1000*360-180);
  const north=Math.min(90,90-v.y/500*180), south=Math.max(-90,90-(v.y+v.h)/500*180);
  for (let lat = Math.ceil(south / step)*step; lat <= north; lat += step) {
    const [, y] = xy(0, lat); node("path", { d: `M0,${y}H1000`, stroke: "#a8c8bc", "stroke-width": ".7", "vector-effect": "non-scaling-stroke" });
  }
  for (let lng = Math.ceil(west / step)*step; lng <= east; lng += step) {
    const [x] = xy(lng, 0); node("path", { d: `M${x},0V500`, stroke: "#a8c8bc", "stroke-width": ".7", "vector-effect": "non-scaling-stroke" });
    const label=node("text", {x:x-(lng >= east-step*.1 ? v.w*.004 : -v.w*.004),"text-anchor":lng >= east-step*.1 ? "end" : "start",y:v.y+v.h*.98,fill:"#486e63","font-family":"monospace","font-size":v.w*.009}); label.textContent=`${Number(lng.toFixed(4))}°`;
  }
  for (const shape of coasts.slice(0, -1)) polygon(shape, styles.land);
  node("polygon", { points: coasts.at(-1).map(([lng,lat]) => xy(lng,lat).join(",")).join(" "), ...styles.land, "vector-effect":"non-scaling-stroke" });
}
function metric(label, value, large = false) {
  const row = document.createElement("div"); row.className = "metric";
  const key = document.createElement("span"); key.className = "metric-label"; key.textContent = label;
  const val = document.createElement("strong"); if (large) val.className = "big"; val.textContent = String(value);
  row.append(key, val); $("results").appendChild(row);
}
function tokens(label, values) {
  const title = document.createElement("div"); title.className = "token-label"; title.textContent = label;
  const list = document.createElement("div"); list.className = "tokens"; list.textContent = values.join(" · ") || "—";
  $("results").append(title, list);
}
function compareResults(moon, goResult, moonMs, goMs) {
  const moonIds = new Set(moon.hits.map(h => state.records[h.index].id));
  const goIds = new Set(goResult.hits.map(h => state.records[h.index].id));
  const onlyMoon = [...moonIds].filter(id => !goIds.has(id));
  const onlyGo = [...goIds].filter(id => !moonIds.has(id));
  const status = document.createElement("p"); status.className = onlyMoon.length || onlyGo.length ? "comparison mismatch" : "comparison";
  status.textContent = onlyMoon.length || onlyGo.length ? `Hit ID differences: MoonBit only ${onlyMoon.length} (${onlyMoon.join(", ") || "—"}); Go only ${onlyGo.length} (${onlyGo.join(", ") || "—"})` : "Hit IDs match";
  for (const [title, result, elapsed] of [["MoonBit JS", moon, moonMs], ["Go S2 Wasm", goResult, goMs]]) {
    const block = document.createElement("section"); block.className = "engine-result";
    const heading = document.createElement("h3"); heading.textContent = title; block.append(heading);
    for (const [label, value] of [["Hits", result.hits.length], ["Candidates", result.candidates.length], ["False positives", result.false_positives], ["Single", formatSingle(elapsed)]]) {
      const metric = document.createElement("div"), name = document.createElement("span"), number = document.createElement("strong");
      metric.className = "engine-metric"; name.textContent = label; number.textContent = value; metric.append(name, number); block.append(metric);
    }
    const details = document.createElement("details"), label = document.createElement("summary"); label.textContent = "Hit details and covering cell tokens"; details.append(label);
    const token = document.createElement("p"); token.className = "engine-tokens"; token.textContent = `TOKENS: ${result.cells.map(c => c.token).join(" · ") || "—"}`; details.append(token);
    const list = document.createElement("ol"); list.className = "hit-list";
    for (const h of [...result.hits].sort((a,b) => a.distance_m - b.distance_m).slice(0,200)) { const p=state.records[h.index], li=document.createElement("li"); li.textContent=`${p.id} · ${p.name} · ${p.category} / ${p.subtype} · ${h.distance_m.toFixed(1)} m`; list.append(li); }
    if (result.hits.length > 200) { const note=document.createElement("p"); note.textContent="Showing the nearest 200"; details.append(note); }
    if (!result.hits.length) { const empty=document.createElement("p"); empty.textContent="0 hits · No points within radius"; details.append(empty); } else details.append(list);
    block.append(details); $("results").append(block);
  }
  $("results").append(status);
}
function circlePoints(lat, lng, radius) {
  const p = Math.PI / 180, angular = radius / 6371010, phi = lat * p, lambda = lng * p;
  return Array.from({ length: 96 }, (_, i) => {
    const bearing = 2 * Math.PI * i / 96;
    const destLat = Math.asin(Math.sin(phi) * Math.cos(angular) + Math.cos(phi) * Math.sin(angular) * Math.cos(bearing));
    const destLon = lambda + Math.atan2(Math.sin(bearing) * Math.sin(angular) * Math.cos(phi), Math.cos(angular) - Math.sin(phi) * Math.sin(destLat));
    return [((destLon / p + 540) % 360) - 180, destLat / p];
  });
}
function readNumber(id) { return Number($(id).value); }
function render() {
  $("selected-lat").textContent = `${state.lat.toFixed(5)}°`;
  $("selected-lng").textContent = `${state.lng.toFixed(5)}°`;
  const level = readNumber("level"), min = readNumber("min-level"), max = readNumber("max-level"), limit = readNumber("max-cells");
  $("level-value").textContent = String(level).padStart(2, "0");
  $("query-lat").value = state.lat; $("query-lng").value = state.lng;
  $("results").replaceChildren(); $("error").hidden = !state.loadError; $("error").textContent = state.loadError; background();
  try {
    const markerScale = state.view.w / 1000;
    for (const p of state.records) { const [x,y] = xy(p.lon,p.lat); node("circle", {cx:x,cy:y,r:2.5*markerScale,fill:"#6b8182"}); }
    if (![level, min, max, limit].every(Number.isInteger) || min < 0 || max > 30 || min > max || limit < 1 || limit > 64) throw Error("Choose valid cover levels (0–30) and 1–64 cells.");
    const selected = JSON.parse(point(state.lat, state.lng, level));
    if (selected.error) throw Error(selected.error);
    if (state.mode === "cell") {
      for (const neighbor of selected.neighbors) cell(neighbor, styles.neighbor);
      cell(selected.parent, styles.selected);
      metric("LEAF CELL ID", selected.leaf.hex);
      metric("LEAF TOKEN", selected.leaf.token);
      metric("FACE / LEAF LEVEL", `${selected.leaf.face} / ${selected.leaf.level}`);
      metric("PARENT TOKEN", selected.parent.token);
      metric("PARENT LEVEL", selected.parent.level, true);
      tokens("FOUR EDGE NEIGHBORS", selected.neighbors.map(n => n.token));
    } else if (state.mode === "viewport") {
      const south = readNumber("south"), west = readNumber("west"), north = readNumber("north"), east = readNumber("east");
      const result = JSON.parse(rectangle(south, west, north, east, min, max, limit));
      if (result.error) throw Error(result.error);
      for (const c of result.cells) cell(c, styles.cover);
      const eastUnwrapped = west > east ? east + 360 : east;
      polygon([[west,south],[eastUnwrapped,south],[eastUnwrapped,north],[west,north]], styles.viewport);
      metric("COVERING CELLS", result.cells.length, true);
      metric("BOUNDS VALID", result.valid ? "YES" : "NO");
      metric("DATE LINE", result.crosses_dateline ? "CROSSED" : "NOT CROSSED");
      metric("LEVEL RANGE", `${min}–${max}`);
      tokens("COVER CELL TOKENS", result.cells.map(c => c.token));
    } else {
      if (state.loadError || !state.records.length) throw Error(state.loadError || "Load valid points before querying.");
      const radius = readNumber("radius");
      const start = performance.now();
      const result = JSON.parse(query_pois(state.lat, state.lng, radius));
      const elapsed = performance.now() - start;
      const goStart = performance.now();
      const goResult = JSON.parse(go_query_pois(state.lat, state.lng, radius));
      const goElapsed = performance.now() - goStart;
      if (goResult.error) throw Error(goResult.error);
      if (result.error) throw Error(result.error);
      for (const c of result.cells) cell(c, styles.cover);
      polygon(circlePoints(state.lat, state.lng, radius), styles.circle);
      const candidates = new Set(result.candidates), hits = new Set(result.hits.map(h => h.index));
      const k = state.view.w / 1000;
      for (const i of candidates) {
        const p = state.records[i], [x,y] = xy(p.lon,p.lat);
        node("circle", { cx:x, cy:y, r:(hits.has(i) ? 4.5 : 3)*k, fill:hits.has(i) ? "#00796a" : candidates.has(i) ? "#df9235" : "#6b8182", stroke:"#f5f4ea", "stroke-width":".7", "vector-effect":"non-scaling-stroke" });
      }
      compareResults(result, goResult, elapsed, goElapsed);
    }
    cross(state.lng, state.lat); $("result-badge").textContent = "COMPUTED";
  } catch (error) {
    $("error").hidden = false; $("error").textContent = error.message; $("result-badge").textContent = "CHECK INPUT";
    cross(state.lng, state.lat);
  }
}
function mapPosition(event) {
  const rect = $("map").getBoundingClientRect();
  const v = state.view, x = v.x + (event.clientX - rect.left) / rect.width * v.w, y = v.y + (event.clientY - rect.top) / rect.height * v.h;
  return { lng: Math.max(-180, Math.min(180, x / 1000 * 360 - 180)), lat: Math.max(-90, Math.min(90, 90 - y / 500 * 180)) };
}
function applyView() { const v=state.view; $("map").setAttribute("viewBox", `${v.x} ${v.y} ${v.w} ${v.h}`); }
function zoom(factor) { const v=state.view, w=Math.max(0.4,Math.min(1000,v.w*factor)), h=w/2; v.x+=(v.w-w)/2; v.y+=(v.h-h)/2; v.w=w; v.h=h; applyView(); render(); }
function fit() { if (state.external) { const [x,y]=xy(118.10,24.55); state.view={x:x-1.1,y:y-0.55,w:2.2,h:1.1}; } else state.view={x:0,y:0,w:1000,h:500}; applyView(); render(); }
let drag = null;
$("map").addEventListener("pointerdown", e => { if (e.button !== 0) return; drag={x:e.clientX,y:e.clientY,startX:e.clientX,startY:e.clientY,moved:false}; e.currentTarget.setPointerCapture(e.pointerId); });
$("map").addEventListener("pointermove", e => { const p=mapPosition(e); $("hover").textContent=`${p.lat.toFixed(4)}° LAT / ${p.lng.toFixed(4)}° LNG`; if (!drag) return; if (Math.hypot(e.clientX-drag.startX,e.clientY-drag.startY)>5) drag.moved=true; if (drag.moved) { const rect=$("map").getBoundingClientRect(); state.view.x-=(e.clientX-drag.x)/rect.width*state.view.w; state.view.y-=(e.clientY-drag.y)/rect.height*state.view.h; applyView(); render(); } drag.x=e.clientX; drag.y=e.clientY; });
$("map").addEventListener("pointerup", e => { if (!drag) return; if (!drag.moved) { invalidateBenchmark(); Object.assign(state,mapPosition(e)); } drag=null; render(); });
$("map").addEventListener("pointercancel", () => { drag=null; });
$("map").addEventListener("wheel", e => { e.preventDefault(); zoom(e.deltaY < 0 ? 0.75 : 1.333333); }, {passive:false});
$("zoom-in").addEventListener("click", () => zoom(0.5)); $("zoom-out").addEventListener("click", () => zoom(2)); $("fit-view").addEventListener("click", fit);
$("reset-point").addEventListener("click", () => { invalidateBenchmark(); state.lat = 0; state.lng = 0; render(); });
for (const button of document.querySelectorAll("[data-mode]")) button.addEventListener("click", () => {
  invalidateBenchmark(); state.mode = button.dataset.mode;
  for (const other of document.querySelectorAll("[data-mode]")) other.classList.toggle("active", other === button);
  $("viewport-controls").hidden = state.mode !== "viewport";
  $("cover-controls").hidden = state.mode !== "viewport";
  $("radius-controls").hidden = state.mode !== "radius";
  $("benchmark").hidden = state.mode !== "radius";
  document.querySelector(".level-label").hidden = state.mode !== "cell";
  render();
});
for (const id of ["level","min-level","max-level","max-cells","south","west","north","east","radius"]) $(id).addEventListener("input", () => { invalidateBenchmark(); render(); });
for (const id of ["query-lat", "query-lng"]) { $(id).addEventListener("input", invalidateBenchmark); $(id).addEventListener("change", () => {
  const lat=readNumber("query-lat"), lng=readNumber("query-lng");
  if (!Number.isFinite(lat) || !Number.isFinite(lng) || lat < -90 || lat > 90 || lng < -180 || lng > 180 || !$("query-lat").value || !$("query-lng").value) { $("error").hidden=false; $("error").textContent="Enter valid latitude and longitude."; return; }
  state.lat=lat; state.lng=lng; render();
}); }
for (const button of document.querySelectorAll("[data-radius]")) button.addEventListener("click", () => { invalidateBenchmark(); $("radius").value=button.dataset.radius; render(); });
$("poi-file").addEventListener("change", async event => {
  invalidateBenchmark(); const file=event.target.files[0]; if (!file) return;
  const start=performance.now();
  try {
    const bytes=await file.arrayBuffer();
    invalidateBenchmark();
    const records=parseJSONL(new TextDecoder("utf-8", {fatal:true}).decode(bytes));
    const indexed=JSON.parse(index_pois(records.flatMap(p => [p.lat,p.lon])));
    if (indexed.error || indexed.count !== records.length) throw Error(indexed.error || "Index build failed.");
    const goIndexed=JSON.parse(go_index_pois(records.flatMap(p => [p.lat,p.lon])));
    if (goIndexed.error || goIndexed.count !== records.length) throw Error(goIndexed.error || "Go index build failed.");
    let digest="SHA-256 unavailable";
    if (globalThis.crypto?.subtle) { const hash=await crypto.subtle.digest("SHA-256",bytes); const hex=[...new Uint8Array(hash)].map(x => x.toString(16).padStart(2,"0")).join(""); digest=hex === "ed97300e15168079c561706b0473a373a9254a3bb111f3cf152d094a7a04d1b8" ? "M8 SHA-256 verified" : `SHA-256 ${hex} (not M8 fingerprint)`; }
    state.records=records; state.external=true; state.loadError=""; state.lat=24.55; state.lng=118.10;
    $("data-status").textContent=`${records.length} local points · ${(performance.now()-start).toFixed(1)} ms · ${digest}`;
    $("attribution").hidden=false; fit();
  } catch (error) {
    invalidateBenchmark(); state.records=[]; state.external=false; state.loadError=`File not loaded: ${error.message}`;
    $("data-status").textContent="No data loaded. Select a valid file or explicitly choose synthetic points."; $("attribution").hidden=true; render();
  }
});
$("synthetic").addEventListener("click", () => { invalidateBenchmark(); index_pois(synthetic.flatMap(p => [p.lat,p.lon])); go_index_pois(synthetic.flatMap(p => [p.lat,p.lon])); state.records=synthetic; state.external=false; state.loadError=""; $("poi-file").value=""; $("data-status").textContent="20 synthetic points · no external data loaded"; $("attribution").hidden=true; fit(); });
$("dateline").addEventListener("click", () => { invalidateBenchmark(); $("south").value = -22; $("west").value = 170; $("north").value = -10; $("east").value = -170; render(); });
$("run-benchmark").addEventListener("click", async () => {
  const button=$("run-benchmark"), output=$("benchmark-output"), version=benchmarkController.version;
  button.disabled=true; output.textContent="Preparing benchmark…";
  try {
    const radius=readNumber("radius"), lat=readNumber("query-lat"), lng=readNumber("query-lng");
    if (state.mode !== "radius" || state.loadError || !state.records.length || !$("radius").value || !$("query-lat").value || !$("query-lng").value || !Number.isFinite(radius) || radius < 0 || radius > 20000000 || lat !== state.lat || lng !== state.lng) throw Error("Choose Radius mode and valid query inputs and data first.");
    const result=await runBenchmark({moon:query_pois, go:go_query_pois, args:[lat,lng,radius], controller:benchmarkController, onProgress:(done,total) => { output.textContent=`Running benchmark: ${done}/${total} rounds`; }});
    if (version !== benchmarkController.version) return;
    output.textContent=`Batch mean median [min–max] · MoonBit JS ${formatBenchmark(result.moon)} · Go S2 Wasm ${formatBenchmark(result.go)} · ${result.iterations} calls per engine / ${result.rounds} rounds · ${result.consistent ? "Hit IDs match" : "Hit IDs differ"}`;
  } catch (error) { if (version === benchmarkController.version) output.textContent=`Benchmark error: ${error.message}`; }
  finally { button.disabled=false; }
});
applyView(); render();
