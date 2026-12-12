#!/usr/bin/env python3
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
"""Render coverage vertices exported by the MoonBit library; no external data."""
import json
import math
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def clip(poly, bound, lower):
    """Clip a polygon against a vertical longitude, inserting seam crossings."""
    out = []
    for a, b in zip(poly, poly[1:] + poly[:1]):
        inside_a = a[0] >= bound if lower else a[0] <= bound
        inside_b = b[0] >= bound if lower else b[0] <= bound
        if inside_a != inside_b:
            t = (bound - a[0]) / (b[0] - a[0])
            out.append((bound, a[1] + t * (b[1] - a[1])))
        if inside_b:
            out.append(b)
    return out


def polygon_parts(vertices, left, right):
    # Unwrap locally, then clip translated copies to the displayed interval.
    points = []
    for lat, lon in vertices:
        if points:
            while lon - points[-1][0] > 180: lon -= 360
            while lon - points[-1][0] < -180: lon += 360
        points.append((lon, lat))
    parts = []
    for shift in (-360, 0, 360):
        p = [(x + shift, y) for x, y in points]
        p = clip(clip(p, left, True), right, False)
        if len(p) >= 3:
            area2 = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(p, p[1:] + p[:1]))
            if abs(area2) > 2e-9:
                parts.append(p)
    return parts


def render(data, name):
    dateline = name == 's1'
    bounds = [(165, 180), (-180, -165)] if dateline else [(40, 51)]
    low, high = (-38, 38) if dateline else (-5, 5)
    panels = [(75, 112, 300, 380), (405, 112, 300, 380)] if dateline else [(125, 112, 530, 380)]
    def project(lon, lat, index):
        left, right = bounds[index]
        x, y, w, h = panels[index]
        return x + (lon-left)/(right-left)*w, y + (high-lat)/(high-low)*h
    lines = ['<svg xmlns="http://www.w3.org/2000/svg" width="780" height="570" viewBox="0 0 780 570" role="img">',
             '<rect width="780" height="570" rx="20" fill="#0d1c2c"/>',
             '<text x="42" y="48" fill="#f5f7fa" font-family="sans-serif" font-size="22" font-weight="700">' + ('Dateline viewport covering' if dateline else '300 km radius · cube face edge') + '</text>',
             '<text x="42" y="76" fill="#a8c1cd" font-family="sans-serif" font-size="14">Real S2 cell vertices · equirectangular projection</text>']
    for i, ((left,right), (x,y,w,h)) in enumerate(zip(bounds,panels)):
        lines.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="#142d3b" stroke="#57717c"/>')
        for cell in data['cells']:
            for part in polygon_parts(cell,left,right):
                p = ' '.join(f'{a:.3f},{b:.3f}' for a,b in (project(lon,lat,i) for lon,lat in part))
                lines.append(f'<polygon points="{p}" fill="#36c9ae" fill-opacity="0.24" stroke="#6be2cd" stroke-width="1.2"/>')
        if dateline:
            # The two halves close at ±180°, the same meridian.
            x1,y1=project(170 if i == 0 else -180,25,i); x2,y2=project(min(right,-170 if i else 180),-25,i)
            if i == 1: x2,y2=project(-170,-25,i)
            lines.append(f'<rect x="{x1:.3f}" y="{y1:.3f}" width="{x2-x1:.3f}" height="{y2-y1:.3f}" fill="none" stroke="#ffd079" stroke-width="2.5" stroke-dasharray="7 4"/>')
        else:
            # Spherical boundary of the scenario's 300 km cap, centered at (0,45).
            radius = 300/6371
            path=[]
            for k in range(181):
                a=2*math.pi*k/180
                lat=math.asin(math.sin(radius)*math.cos(a))
                lon=math.radians(45)+math.atan2(math.sin(a)*math.sin(radius),math.cos(radius))
                px,py=project(math.degrees(lon),math.degrees(lat),i)
                path.append(f'{px:.3f},{py:.3f}')
            lines.append('<polyline points="'+' '.join(path)+'" fill="none" stroke="#ffd079" stroke-width="2.5"/>')
            px1,py1=project(45,low,i); px2,py2=project(45,high,i)
            lines.append(f'<line x1="{px1:.3f}" y1="{py1:.3f}" x2="{px2:.3f}" y2="{py2:.3f}" stroke="#bac5d2" stroke-dasharray="4 5"/>')
            for r, color in [(0,'#fff'),(299.9,'#ffd079'),(300.1,'#fa8190')]:
                px,py=project(45,r/6371/0.017453292519943295,i)
                lines.append(f'<circle cx="{px:.3f}" cy="{py:.3f}" r="4.5" fill="{color}" stroke="#0d1c2c"/>')
        lines.append(f'<text x="{x}" y="{y+h+23}" fill="#a8c1cd" font-family="sans-serif" font-size="13">{left}°</text>')
        lines.append(f'<text x="{x+w}" y="{y+h+23}" text-anchor="end" fill="#a8c1cd" font-family="sans-serif" font-size="13">{right}°</text>')
    legend = 'Teal: covering cells  ·  Amber: viewport  ·  seam: ±180°' if dateline else 'Teal: covering cells  ·  Amber: radius  ·  points: center, r−0.1 km, r+0.1 km'
    lines += [f'<text x="42" y="548" fill="#c7d7df" font-family="sans-serif" font-size="13">{legend}</text>', '</svg>']
    return '\n'.join(lines)+'\n'


def main():
    output = subprocess.check_output(['moon','run','--quiet','benchmarks/covering-export','--target','native','--release'], cwd=ROOT, text=True)
    decoder = json.JSONDecoder()
    data = []
    while output.strip():
        obj, end = decoder.raw_decode(output.lstrip())
        data.append(obj)
        output = output.lstrip()[end:]
    if [x['name'] for x in data] != ['s1', 's2'] or any(not x['cells'] for x in data):
        raise ValueError('unexpected covering export')
    for item, filename in zip(data, ('s1-dateline-covering.svg','s2-cap-radius-covering.svg')):
        (ROOT/'docs/assets'/filename).write_text(render(item,item['name']))
        print(filename, len(item['cells']), 'cells')

if __name__ == '__main__':
    main()
