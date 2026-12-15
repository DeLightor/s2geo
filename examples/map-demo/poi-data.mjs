// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

export function parseJSONL(text) {
  const lines = text.split(/\r?\n/);
  const records = [];
  const ids = new Set();
  for (let i = 0; i < lines.length; i++) {
    if (!lines[i].trim()) continue;
    let row;
    try { row = JSON.parse(lines[i]); } catch { throw Error(`Invalid JSON on line ${i + 1}`); }
    if (!row || typeof row !== "object" ||
        !["id", "name", "category", "subtype"].every(k => typeof row[k] === "string" && row[k].length > 0) ||
        typeof row.lat !== "number" || !Number.isFinite(row.lat) || row.lat < -90 || row.lat > 90 ||
        typeof row.lon !== "number" || !Number.isFinite(row.lon) || row.lon < -180 || row.lon > 180 || ids.has(row.id)) {
      throw Error(`Invalid or duplicate POI on line ${i + 1}`);
    }
    ids.add(row.id);
    records.push(row);
  }
  if (!records.length) throw Error("The file contains no POIs.");
  return records;
}
