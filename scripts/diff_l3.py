#!/usr/bin/env python3
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
"""L3 covering validation; fail closed on missing samples or output."""
import json
import math
import os
from pathlib import Path
import random
import re
import subprocess
import tempfile
import diff_gate as gate


def corpus(path):
    data = json.loads(path.read_text())
    cases = data.get('cap_cell_tangencies')
    if not isinstance(cases, list) or not cases:
        raise RuntimeError('missing persistent cap tangencies')
    for case in cases:
        if len(case.get('center_f64_hex', [])) != 3 or len(case.get('point_f64_hex', [])) != 3:
            raise RuntimeError('invalid persistent tangent')
        for bits in case['center_f64_hex'] + case['point_f64_hex'] + [case['height_f64_hex']]:
            gate.hx(bits)
    return cases


def parse_coverings(output, count):
    observed = {}
    for line in output.splitlines():
        if not line.startswith('L3|'):
            continue
        m = re.fullmatch(r'L3\|(\d+)\|([0-9a-f]+|empty)', line)
        if not m:
            raise RuntimeError('invalid L3 result: ' + line)
        index = int(m.group(1))
        if index >= count:
            raise RuntimeError('unexpected case index')
        observed.setdefault(index, []).append(m.group(2))
    if set(observed) != set(range(count)):
        raise RuntimeError('missing L3 case output')
    result = []
    for index in range(count):
        values = observed[index]
        if values[0] != 'empty' or 'empty' in values[1:]:
            raise RuntimeError('missing or duplicate L3 case marker')
        result.append([int(v, 16) for v in values[1:]])
    return result


def moon_double(value):
    return gate.hx(gate.fhex(value)) + '.reinterpret_as_double()'


def boundary_samples(case):
    kind, values, _ = case
    if kind == 'cap':
        x,y,z,height = values
        if not 0 <= height <= 2:
            return []
        n = math.sqrt(x*x+y*y+z*z)
        x,y,z = x/n,y/n,z/n
        # A unit tangent orthogonal to the center.
        if abs(z) < 0.9:
            t = math.hypot(x,y)
            tangent = (-y/t, x/t, 0.)
        else:
            t = math.hypot(x,z)
            tangent = (z/t, 0., -x/t)
        radius = math.acos(max(-1., min(1., 1.-height)))
        result = []
        for theta in (max(0., radius-1e-12), radius, min(math.pi, radius+1e-12)):
            for sign in (-1., 1.):
                result.append(tuple(math.cos(theta)*c + sign*math.sin(theta)*d for c,d in zip((x,y,z),tangent)))
        return result
    lat,lng,lat_size,lng_size = values
    def wrap(value):
        return (value + 180.) % 360. - 180.
    result = []
    for sign in (-1., 1.):
        for offset in (-1e-10, 0., 1e-10):
            for plat, plng in ((max(-90., min(90., lat + sign*(lat_size/2.+offset))), lng),
                               (lat, wrap(lng + sign*(lng_size/2.+offset)))):
                a,b = math.radians(plat), math.radians(plng)
                result.append((math.cos(a)*math.cos(b), math.cos(a)*math.sin(b), math.sin(a)))
    return result


def emit_case(index, case):
    kind, values, opts = case
    a = lambda v: moon_double(v)
    opts_text = ', '.join(map(str, opts))
    lines = [f'  let opts{index} = @s2geo.CoverOptions::new({opts_text}).unwrap()',
             f'  let rc{index} = @s2geo.RegionCoverer::new(opts{index}, @s2geo.CoverageBudget::default())']
    if kind == 'cap':
        x,y,z,h = values
        lines += [f'  let reg{index} = @s2geo.Cap::from_center_height(@s2geo.Point3::new({a(x)}, {a(y)}, {a(z)}).unwrap(), {a(h)}).unwrap()',
                  f'  let cover{index} = rc{index}.cover_cap(reg{index}).unwrap()',
                  f'  let anchor{index} = @s2geo.Point3::new({a(x)}, {a(y)}, {a(z)}).unwrap()']
    else:
        lat,lng,lat_size,lng_size = values
        lines += [f'  let reg{index} = @s2geo.LatLngRect::from_center_size(@s2geo.LatLng::from_degrees({a(lat)}, {a(lng)}).unwrap(), @s2geo.Angle::from_degrees({a(lat_size)}).unwrap(), @s2geo.Angle::from_degrees({a(lng_size)}).unwrap())',
                  f'  let cover{index} = rc{index}.cover_rect(reg{index}).unwrap()',
                  f'  let anchor{index} = @s2geo.CellId::from_lat_lng(@s2geo.LatLng::from_degrees({a(lat)}, {a(lng)}).unwrap()).to_point()']
    minimum,maximum,mod,_ = opts
    lines += [f'  let ids{index} = cover{index}.cell_ids()',
              f'  let normalized{index} = cover{index}.normalized()',
              f'  if reg{index}.contains_point(anchor{index}) {{ assert_true(normalized{index}.contains_point(anchor{index})) }}',
              f'  println("L3|{index}|empty")',
              f'  for i in 0..<ids{index}.length() {{',
              f'    let id = ids{index}[i]',
              f'    assert_true(id.level() >= {minimum} && id.level() <= {maximum} && (id.level() - {minimum}) % {mod} == 0)',
              f'    if i > 0 {{ assert_true(ids{index}[i - 1].range_max() < id.range_min()) }}',
              f'    assert_true(normalized{index}.contains_cell_id(id))',
              f'    println("L3|{index}|" + id.raw().to_string(radix=16))',
              '  }',
              '  for face in 0..<6 {',
              '    for id in @s2geo.CellId::from_face(face).unwrap().descendants(3, 64).unwrap() {',
              '      let cell = @s2geo.Cell::from_cell_id(id)',
              '      let samples = cell.vertices()',
              '      samples.push(cell.center())',
              '      for point in samples {',
              f'        if reg{index}.contains_point(point) {{',
              f'          assert_true(reg{index}.may_intersect_cell(cell))',
              f'          assert_true(normalized{index}.contains_point(point))',
              '        }',
              f'        if reg{index}.contains_cell(cell) {{ assert_true(reg{index}.contains_point(point)) }}',
              '      }',
              '    }',
              '  }']
    for number, (x,y,z) in enumerate(boundary_samples(case)):
        name = f'sample{index}_{number}'
        lines += [f'  let {name} = @s2geo.Point3::new({a(x)}, {a(y)}, {a(z)}).unwrap()',
                  f'  let sample_cell{index}_{number} = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_point({name}))',
                  f'  if reg{index}.contains_point({name}) {{ assert_true(normalized{index}.contains_point({name})); assert_true(reg{index}.may_intersect_cell(sample_cell{index}_{number})) }}',
                  f'  if reg{index}.contains_cell(sample_cell{index}_{number}) {{ assert_true(reg{index}.contains_point({name})) }}']
    return '\n'.join(lines)


def generate_cases(seed):
    rng = random.Random(seed)
    cases = [('cap', (1.,0.,0.,0.1), (0,5,1,8)),
             ('cap', (1.,0.,0.,-1.), (0,5,1,8)),
             ('cap', (1.,0.,0.,0.), (0,5,1,8)),
             ('cap', (1.,0.,0.,2.), (1,3,1,1)),
             ('cap', (0.,0.,1.,0.01), (1,5,2,12)),
             ('cap', (-1.,0.,0.,1.), (0,4,1,8)),
             ('rect', (0.,180.,20.,30.), (1,5,1,8)),
             ('rect', (0.,math.nextafter(-180., 0.),0.1,0.2), (0,5,1,8)),
             ('rect', (85.,-179.,10.,45.), (0,5,2,12)),
             ('rect', (math.nextafter(90., 0.),0.,0.01,90.), (0,5,1,8)),
             ('rect', (-90.,0.,0.,360.), (1,4,1,8))]
    for _ in range(10):
        lat, lng = rng.uniform(-85,85), rng.uniform(-180,180)
        rlat, rlng = math.radians(lat), math.radians(lng)
        center = (math.cos(rlat)*math.cos(rlng), math.cos(rlat)*math.sin(rlng), math.sin(rlat))
        cases.append(('cap', (*center, rng.uniform(0.001, 1.8)), (rng.randrange(0,3),5,rng.randrange(1,4),rng.randrange(1,13))))
        cases.append(('rect', (lat,lng,rng.uniform(1,50),rng.uniform(1,100)), (rng.randrange(0,3),5,rng.randrange(1,4),rng.randrange(1,13))))
    return cases


def request(index, case):
    kind, values, (minimum,maximum,mod,maxcells) = case
    fields = ('x_f64_hex','y_f64_hex','z_f64_hex','height_f64_hex') if kind == 'cap' else ('lat_f64_hex','lng_f64_hex','lat_size_f64_hex','lng_size_f64_hex')
    return dict(id=str(index), op='cover_'+kind, min_level=minimum, max_level=maximum,
                level_mod=mod, max_cells=maxcells, **dict(zip(fields, map(gate.fhex, values))))


def run_l3(seed, targets):
    tangent = corpus(gate.ROOT / 'testdata/l3_vectors.json')[0]
    cases = generate_cases(seed)
    module = json.loads(gate.command(['go', 'mod', 'download', '-json', 'github.com/golang/geo'], gate.ORACLE))
    if json.loads(Path(module['Info']).read_text()).get('Origin', {}).get('Hash') != gate.EXPECTED_SHA:
        raise RuntimeError('upstream hash mismatch')
    gate.command(['go','mod','verify'], gate.ORACLE)
    with tempfile.TemporaryDirectory(prefix='s2l3-', dir=os.environ.get('TMPDIR')) as directory:
        binary = Path(directory) / 'oracle'
        gate.command(['go','build','-o',str(binary),'.'], gate.ORACLE)
        requests = [request(i,case) for i,case in enumerate(cases)]
        x,y,z = tangent['center_f64_hex']
        px,py,pz = tangent['point_f64_hex']
        requests.append(dict(id='tangent',op='cap_geometry', x_f64_hex=x,y_f64_hex=y,z_f64_hex=z,other_x_f64_hex=px,other_y_f64_hex=py,other_z_f64_hex=pz,height_f64_hex=tangent['height_f64_hex'],other_height_f64_hex=gate.fhex(0),cell_id_hex='1000000000000000'))
        rows = gate.exchange(binary, requests)
        probe = rows.pop()
        if not probe['contains_point'] or probe['intersects_cell']:
            raise RuntimeError('Go tangent regression changed')
        fixture = gate.GENERATED
        if fixture.exists():
            raise RuntimeError('refusing to overwrite generated fixture')
        def point(bits):
            return '@s2geo.Point3::new(' + ','.join(gate.hx(x) + '.reinterpret_as_double()' for x in bits) + ').unwrap()'
        probe_code = f'''
  let tangent_center = {point(tangent['center_f64_hex'])}
  let tangent_point = {point(tangent['point_f64_hex'])}
  let tangent_cap = @s2geo.Cap::from_center_height(tangent_center, {gate.hx(tangent['height_f64_hex'])}.reinterpret_as_double()).unwrap()
  let tangent_cell = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face({tangent['face']}).unwrap())
  assert_true(tangent_cell.contains_point(tangent_point))
  assert_true(tangent_cap.contains_point(tangent_point))
  assert_true(tangent_cap.may_intersect_cell(tangent_cell))
  let budget_opts = @s2geo.CoverOptions::new(2, 2, 1, 1).unwrap()
  let limited_candidates = @s2geo.RegionCoverer::new(budget_opts, @s2geo.CoverageBudget::new(10, 1000, 10000).unwrap())
  let limited_output = @s2geo.RegionCoverer::new(budget_opts, @s2geo.CoverageBudget::new(1000, 10, 10000).unwrap())
  let limited_steps = @s2geo.RegionCoverer::new(budget_opts, @s2geo.CoverageBudget::new(1000, 1000, 10).unwrap())
  assert_true(limited_candidates.cover_cap(@s2geo.Cap::full()) is Err(@s2geo.S2Error::ResourceLimit))
  assert_true(limited_output.cover_cap(@s2geo.Cap::full()) is Err(@s2geo.S2Error::ResourceLimit))
  assert_true(limited_steps.cover_cap(@s2geo.Cap::full()) is Err(@s2geo.S2Error::ResourceLimit))
'''
        fixture.write_text('///|\ntest "s2diff_l3_cases" {\n' + probe_code + '\n'.join(emit_case(i,c) for i,c in enumerate(cases)) + '\n}\n')
        try:
            for target in targets:
                p = subprocess.run(['moon','test','--target',target,'--filter','s2diff_l3_cases'],cwd=gate.ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
                if not gate.valid_test_summary(p.returncode,p.stdout,1):
                    raise RuntimeError(f'{target} L3 violation or failed test:\n{p.stdout}')
                actual = parse_coverings(p.stdout,len(cases))
                exact = sum(ids == [int(h,16) for h in row['cell_ids_hex']] for ids,row in zip(actual,rows))
                print(f'{target}: exact_match={exact} different_but_valid={len(cases)-exact} violation=0 resource_limit=3 reference_failure=0; sampled 384 cells x 5 points per case', flush=True)
        finally:
            fixture.unlink(missing_ok=True)
    print(f'L3 seed={seed} upstream={gate.EXPECTED_SHA} cases={len(cases)} tangent_go_false_negative=1',flush=True)
