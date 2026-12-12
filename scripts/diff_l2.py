#!/usr/bin/env python3
"""Incremental M2 gate; incomplete opcode coverage remains fail-closed."""
import json
import math
import os
from pathlib import Path
import random
import subprocess
import struct
import tempfile
from toml_compat import loads as _loads

import diff_gate as gate


def verify_invalid_responses(rows, expected_errors):
    if not expected_errors or len(rows) != len(expected_errors):
        raise RuntimeError('incorrect L2 invalid response count')
    for row, expected in zip(rows, expected_errors):
        if row.get('ok') is not False or row.get('error') != expected:
            raise RuntimeError(f'incorrect L2 invalid response: {row}')


def axis_tolerance(condition):
    if math.isnan(condition) or condition < 0:
        raise ValueError("invalid condition number")
    return min(1e-9, max(1e-14, 32 * 2**-53 * condition))


def union_axis_tolerances(result):
    sums, absolute = result['centroid_sums_hex'], result['centroid_abs_sums_hex']
    if len(sums) != 3 or len(absolute) != 3:
        raise RuntimeError('incorrect oracle centroid dimensions')
    def decode(value):
        gate.hx(value)
        result = struct.unpack('>d', bytes.fromhex(value))[0]
        if not math.isfinite(result):
            raise RuntimeError('non-finite oracle centroid sum')
        return result
    tolerances = []
    for summed, magnitude in zip(sums, absolute):
        summed, magnitude = decode(summed), decode(magnitude)
        if magnitude < 0:
            raise RuntimeError('negative centroid absolute sum')
        condition = magnitude / abs(summed) if summed else (math.inf if magnitude else 1.0)
        tolerances.append(axis_tolerance(condition))
    return tolerances


def emit_union_cap_comparison(expression, cap, tolerances):
    if len(cap) != 4 or len(tolerances) != 3:
        raise RuntimeError('incorrect oracle cap dimensions')
    lines = []
    for axis, value, tolerance in zip(('x', 'y', 'z'), cap, tolerances):
        lines.append(f'  let delta_{axis} = {expression}.center().{axis}() - {gate.hx(value)}.reinterpret_as_double()')
        lines.append(f'  assert_true(delta_{axis}.abs() <= {gate.hx(gate.fhex(tolerance))}.reinterpret_as_double())')
    lines.append('  let center_delta = (delta_x * delta_x + delta_y * delta_y + delta_z * delta_z).sqrt()')
    lines.append(f'  assert_true(({expression}.height() - {gate.hx(cap[3])}.reinterpret_as_double()).abs() <= 0.00000000000001 + 1.01 * center_delta)')
    return lines


def emit_bounds(expression, result, axis_tolerances=None):
    rect = result['rect_bounds_hex']
    cap = result['cap_bounds_hex']
    if len(rect) != 4 or len(cap) != 4:
        raise RuntimeError('incorrect oracle bound dimensions')
    lines = []
    for accessor, value in zip(('lat_interval().lo()', 'lat_interval().hi()', 'lng_interval().lo()', 'lng_interval().hi()'), rect):
        lines.append(f'  assert_true(({expression}.rect_bound().{accessor} - {gate.hx(value)}.reinterpret_as_double()).abs() <= 0.00000000000001)')
    if axis_tolerances is not None:
        lines.extend(emit_union_cap_comparison(expression + '.cap_bound()', cap, axis_tolerances))
    else:
        for accessor, value in zip(('center().x()', 'center().y()', 'center().z()', 'height()'), cap):
            lines.append(f'  assert_true(({expression}.cap_bound().{accessor} - {gate.hx(value)}.reinterpret_as_double()).abs() <= 0.00000000000001)')
    return lines


def emit_cell(index, request, result):
    lines = [f'///|\ntest "s2diff_l2_cell_{index}" {{']
    lines.append(f'  let id = @s2geo.CellId::from_raw(0x{request["cell_id_hex"]}UL).unwrap()')
    lines.append('  let cell = @s2geo.Cell::from_cell_id(id)')
    lines.append(f'  let other = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_raw(0x{request["other_id_hex"]}UL).unwrap())')
    coords = ','.join(f'0x{request[axis+"_f64_hex"]}UL.reinterpret_as_double()' for axis in ('x','y','z'))
    lines.append(f'  let point = @s2geo.Point3::new({coords}).unwrap()')
    lines.append('  assert_eq(cell.id(), id)')
    lines.append(f'  assert_eq(cell.orientation(), {result["orientation"]})')
    lines.append(f'  assert_eq(cell.face(), {result["face"]})')
    lines.append(f'  assert_eq(cell.level(), {result["level"]})')
    lines.append(f'  assert_eq(cell.is_leaf(), {str(result["level"] == 30).lower()})')
    for method, field in [('contains_point', 'contains_point'), ('contains_cell', 'contains'), ('may_intersect', 'intersects')]:
        argument = 'point' if method == 'contains_point' else 'other'
        lines.append(f'  assert_eq(cell.{method}({argument}), {str(result[field]).lower()})')
    lines.append('  let vertices = cell.vertices()')
    lines.append('  assert_eq(vertices.length(), 4)')
    if len(result['vertices_hex']) != 4:
        raise RuntimeError('incorrect oracle vertex count')
    for vertex, axes in enumerate(result['vertices_hex']):
        if len(axes) != 3:
            raise RuntimeError('incorrect oracle vertex dimension')
        for axis, value in zip(('x','y','z'), axes):
            lines.append(f'  assert_true((vertices[{vertex}].{axis}() - 0x{value}UL.reinterpret_as_double()).abs() <= 0.000000000000003)')
    if len(result['vertices_latlng_hex']) != 4:
        raise RuntimeError('incorrect oracle vertex latitude/longitude count')
    lines.append('  let vertex_latlng = cell.vertices_latlng()')
    lines.append('  assert_eq(vertex_latlng.length(), 4)')
    for index, values in enumerate(result['vertices_latlng_hex']):
        if len(values) != 2:
            raise RuntimeError('incorrect oracle vertex latitude/longitude dimension')
        lines.append(f'  assert_eq(cell.vertex({index}).unwrap(), vertices[{index}])')
        for axis, value in zip(('lat_degrees', 'lng_degrees'), values):
            lines.append(f'  assert_true((vertex_latlng[{index}].{axis}() - {gate.hx(value)}.reinterpret_as_double()).abs() * 0.017453292519943295 <= 0.00000000000001)')
    lines.append('  assert_true(cell.vertex(-1) is Err(@s2geo.S2Error::InvalidVertex))')
    lines.append('  assert_true(cell.vertex(4) is Err(@s2geo.S2Error::InvalidVertex))')
    lines.append('  let center = cell.center()')
    for axis in ('x','y','z'):
        value = result[axis+'_f64_hex']
        lines.append(f'  assert_true((center.{axis}() - 0x{value}UL.reinterpret_as_double()).abs() <= 0.000000000000003)')
    relative = max(0.00000000000005, 0.000000000000003 * 2 ** result['level'])
    for method in ('exact_area', 'approx_area', 'average_area'):
        value = result[method+'_hex']
        lines.append(f'  let {method} = 0x{value}UL.reinterpret_as_double()')
        lines.append(f'  assert_true({method} > 0.0 && (cell.{method}() - {method}).abs() <= {method} * {relative:.17f})')
    lines.extend(emit_bounds('cell', result))
    lines.append('}')
    return '\n'.join(lines)


def emit_cap(index, request, result):
    lines = [f'///|\ntest "s2diff_l2_cap_{index}" {{']
    for name, prefix in [('center', ''), ('other_center', 'other_')]:
        coords = ','.join(f'0x{request[prefix+axis+"_f64_hex"]}UL.reinterpret_as_double()' for axis in ('x','y','z'))
        lines.append(f'  let {name} = @s2geo.Point3::new({coords}).unwrap()')
    lines.append(f'  let cap = @s2geo.Cap::from_center_height(center, 0x{request["height_f64_hex"]}UL.reinterpret_as_double()).unwrap()')
    lines.append(f'  let other = @s2geo.Cap::from_center_height(other_center, 0x{request["other_height_f64_hex"]}UL.reinterpret_as_double()).unwrap()')
    lines.append(f'  let cell = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_raw(0x{request["cell_id_hex"]}UL).unwrap())')
    for method, field, argument in [('is_empty','is_empty',''), ('is_full','is_full',''), ('is_valid','is_valid',''), ('contains_point','contains_point','other_center'), ('contains_cap','contains','other'), ('intersects_cap','intersects','other'), ('contains_cell','contains_cell','cell'), ('may_intersect_cell','intersects_cell','cell')]:
        lines.append(f'  assert_eq(cap.{method}({argument}), {str(result[field]).lower()})')
    for method, field in [('height','height_f64_hex'), ('radius','radius_f64_hex'), ('area','area_f64_hex')]:
        lines.append(f'  assert_true((cap.{method}() - 0x{result[field]}UL.reinterpret_as_double()).abs() <= 0.00000000000001)')
    lines.append('  assert_true(@s2geo.Cap::empty().is_empty())')
    lines.append('  assert_true(@s2geo.Cap::full().is_full())')
    lines.append('  assert_eq(cap.cap_bound(), cap)')
    lines.append('  assert_eq(@s2geo.Cap::from_point(center).unwrap().center(), center)')
    lines.append(f'  let angle_cap = @s2geo.Cap::from_center_angle(center, @s2geo.Angle::from_radians(0x{request["height_f64_hex"]}UL.reinterpret_as_double()).unwrap()).unwrap()')
    lines.append(f'  let area_cap = @s2geo.Cap::from_center_area(center, 0x{request["height_f64_hex"]}UL.reinterpret_as_double()).unwrap()')
    lines.append('  let added_cap = cap.add_point(other_center).unwrap()')
    lines.append('  let union_cap = cap.union(other)')
    for expression, field in [('added_cap', 'added_cap_hex'), ('union_cap', 'union_cap_hex'), ('angle_cap', 'angle_cap_hex'), ('area_cap', 'area_cap_hex')]:
        if len(result[field]) != 4:
            raise RuntimeError('incorrect oracle extended cap dimensions')
        for accessor, value in zip(('center().x()', 'center().y()', 'center().z()', 'height()'), result[field]):
            lines.append(f'  assert_true(({expression}.{accessor} - {gate.hx(value)}.reinterpret_as_double()).abs() <= 0.00000000000001)')
    if len(result['cap_rect_hex']) != 4:
        raise RuntimeError('incorrect oracle cap rectangle dimensions')
    for accessor, value in zip(('lat_interval().lo()', 'lat_interval().hi()', 'lng_interval().lo()', 'lng_interval().hi()'), result['cap_rect_hex']):
        lines.append(f'  assert_true((cap.rect_bound().{accessor} - {gate.hx(value)}.reinterpret_as_double()).abs() <= 0.00000000000001)')
    lines.append('}')
    return '\n'.join(lines)


def emit_union(index, request, result):
    lines = [f'///|\ntest "s2diff_l2_union_{index}" {{']
    for name, field in [('first', 'cell_ids_hex'), ('other', 'other_ids_hex')]:
        values = ','.join(f'@s2geo.CellId::from_raw(0x{value}UL).unwrap()' for value in request[field])
        lines.append(f'  let {name} = @s2geo.NormalizedCellUnion::from_cell_ids([{values}])')
    lines.append(f'  let probe = @s2geo.CellId::from_raw(0x{request["cell_id_hex"]}UL).unwrap()')
    lines.append(f'  assert_eq(first.contains_point(probe.to_point()), {str(result["contains_point"]).lower()})')
    lines.append(f'  assert_eq(first.len(), {len(result["cell_ids_hex"])})')
    lines.append('  assert_eq(@s2geo.NormalizedCellUnion::normalize(first.cell_ids()), first)')
    denorm = ','.join(f'0x{value}UL' for value in result['denormalized_hex'])
    lines.append(f'  assert_eq(first.denormalize(2, 1).unwrap().map(fn(id) {{ id.raw() }}), [{denorm}])')
    for method, field, argument in [('is_empty','is_empty',''), ('contains_cell_id','contains_cell','probe'), ('intersects_cell_id','intersects_cell','probe'), ('contains_union','contains','other'), ('intersects_union','intersects','other')]:
        lines.append(f'  assert_eq(first.{method}({argument}), {str(result[field]).lower()})')
    for expression, field in [('first','cell_ids_hex'), ('first.union(other)','union_ids_hex'), ('first.intersection(other)','intersection_ids_hex'), ('first.difference(other)','difference_ids_hex')]:
        values = ','.join(f'0x{value}UL' for value in result[field])
        lines.append(f'  assert_eq({expression}.cell_ids().map(fn(id) {{ id.raw() }}), [{values}])')
    for method in ('exact_area', 'approx_area', 'average_area'):
        value = result[method+'_hex']
        lines.append(f'  let {method} = 0x{value}UL.reinterpret_as_double()')
        lines.append(f'  assert_true((first.{method}() - {method}).abs() <= {method} * 0.0000035)')
    lines.extend(emit_bounds('first', result, union_axis_tolerances(result)))
    lines.append('  for id in first.cell_ids() {')
    lines.append('    let constituent = @s2geo.Cell::from_cell_id(id)')
    lines.append('    assert_true(first.cap_bound().contains_cell(constituent))')
    lines.append('    assert_true(first.cap_bound().height() >= constituent.cap_bound().height())')
    lines.append('    assert_true(first.rect_bound().contains_cell(constituent))')
    lines.append('  }')
    lines.append('}')
    return '\n'.join(lines)


def emit_rect(index, request, result):
    lines = [f'///|\ntest "s2diff_l2_rect_{index}" {{']
    for name, prefix in [('first', ''), ('other', 'other_')]:
        def value(field):
            return f'0x{request[prefix+field+"_f64_hex"]}UL.reinterpret_as_double()'
        lines.append(f'  let {name}_center = @s2geo.LatLng::from_degrees({value("lat")}, {value("lng")}).unwrap()')
        lines.append(f'  let {name} = @s2geo.LatLngRect::from_center_size({name}_center, @s2geo.Angle::from_degrees({value("lat_size")}).unwrap(), @s2geo.Angle::from_degrees({value("lng_size")}).unwrap())')
    coords = ','.join(f'0x{request[axis+"_f64_hex"]}UL.reinterpret_as_double()' for axis in ('x','y','z'))
    lines.append(f'  let point = @s2geo.Point3::new({coords}).unwrap()')
    lines.append(f'  let cell = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_raw(0x{request["cell_id_hex"]}UL).unwrap())')
    for method, field, argument in [('is_empty','is_empty',''), ('is_full','is_full',''), ('is_valid','is_valid',''), ('is_point','is_point',''), ('contains_latlng','contains_latlng','other_center'), ('contains_point','contains_point','point'), ('contains_rect','contains','other'), ('intersects_rect','intersects','other'), ('contains_cell','contains_cell','cell')]:
        lines.append(f'  assert_eq(first.{method}({argument}), {str(result[field]).lower()})')
    for expression, field in [('first','rect_bounds_hex'), ('first.union(other)','union_bounds_hex'), ('first.intersection(other)','intersection_bounds_hex')]:
        values = result[field]
        if len(values) != 4:
            raise RuntimeError('incorrect oracle rectangle bounds count')
        for accessor, value in zip(('lat_interval().lo()', 'lat_interval().hi()', 'lng_interval().lo()', 'lng_interval().hi()'), values):
            lines.append(f'  assert_true(({expression}.{accessor} - 0x{value}UL.reinterpret_as_double()).abs() <= 0.00000000000001)')
    if len(result['rect_center_size_hex']) != 4 or len(result['rect_cap_hex']) != 4 or len(result['point_rect_hex']) != 4:
        raise RuntimeError('incorrect oracle extended rect dimensions')
    for expression, value in zip(('first.center().lat_degrees()', 'first.center().lng_degrees()', 'first.size().lat_degrees()', 'first.size().lng_degrees()'), result['rect_center_size_hex']):
        lines.append(f'  assert_true(({expression} - {gate.hx(value)}.reinterpret_as_double()).abs() * 0.017453292519943295 <= 0.00000000000001)')
    for accessor, value in zip(('center().x()', 'center().y()', 'center().z()', 'height()'), result['rect_cap_hex']):
        lines.append(f'  assert_true((first.cap_bound().{accessor} - {gate.hx(value)}.reinterpret_as_double()).abs() <= 0.00000000000001)')
    for accessor, value in zip(('lat_interval().lo()', 'lat_interval().hi()', 'lng_interval().lo()', 'lng_interval().hi()'), result['point_rect_hex']):
        lines.append(f'  assert_true((@s2geo.LatLngRect::from_latlng(first_center).{accessor} - {gate.hx(value)}.reinterpret_as_double()).abs() <= 0.00000000000001)')
    lines.append('  assert_true(@s2geo.LatLngRect::empty().is_empty())')
    lines.append('  assert_true(@s2geo.LatLngRect::full().is_full())')
    lines.append('  assert_eq(first.rect_bound(), first)')
    lines.append(f'  assert_true((first.area() - 0x{result["area_f64_hex"]}UL.reinterpret_as_double()).abs() <= 0.00000000000002)')
    lines.append('}')
    return '\n'.join(lines)


def load_persistent_vectors(path):
    corpus = json.loads(path.read_text())
    required = {'cell_geometry', 'cap_geometry', 'cell_union', 'rect_geometry'}
    if set(corpus) != required:
        raise RuntimeError('persistent L2 vector categories missing or extra')
    for op, rows in corpus.items():
        if not isinstance(rows, list) or not rows or any(not isinstance(row, dict) or row.get('op') != op for row in rows):
            raise RuntimeError('invalid persistent L2 vectors: ' + op)
    return corpus


def incorporate_persistent(requests, rows):
    if not rows or len(rows) > len(requests):
        raise RuntimeError('invalid persistent L2 vector count')
    for index, row in enumerate(rows, start=len(requests) - len(rows)):
        requests[index] = dict(row, id=str(index))


def run_l2(seed, targets):
    lock = _loads((gate.ROOT / 'tools/upstream.lock').read_text())
    if lock.get('commit_sha') != gate.EXPECTED_SHA:
        raise RuntimeError('upstream.lock commit mismatch')
    module = json.loads(gate.command(['go', 'mod', 'download', '-json', 'github.com/golang/geo'], gate.ORACLE))
    metadata = json.loads(Path(module['Info']).read_text())
    if metadata.get('Origin', {}).get('Hash') != gate.EXPECTED_SHA:
        raise RuntimeError('oracle module commit mismatch')
    gate.command(['go', 'mod', 'verify'], gate.ORACLE)
    corpus = load_persistent_vectors(gate.ROOT / "testdata/l2_vectors.json")
    rng = random.Random(seed)
    count = 600
    with tempfile.TemporaryDirectory(prefix='s2l2-', dir=os.environ.get('TMPDIR')) as temporary:
        binary = Path(temporary) / 'oracle'
        gate.command(['go', 'build', '-o', str(binary), '.'], gate.ORACLE)
        cell_requests = []
        for index in range(count):
            level = 0 if index < 6 else ([1, 15, 29, 30][index % 4] if index < 102 else rng.randrange(31))
            cell_requests.append({'id': str(index), 'op': 'face_pos_level', 'face': index % 6, 'pos_hex': f'{rng.getrandbits(61):016x}', 'level': level})
        cells = gate.exchange(binary, cell_requests)
        seams = [(1,1,0), (1,-1,0), (-1,1,0), (-1,-1,0), (1,0,1), (1,0,-1), (0,1,1), (0,-1,-1)]
        requests = []
        for index, cell in enumerate(cells):
            point = seams[index % len(seams)] if index < 96 else tuple(rng.uniform(-1, 1) for _ in range(3))
            requests.append({'id': str(index), 'op': 'cell_geometry', 'cell_id_hex': cell['cell_id_hex'], 'other_id_hex': cells[index if index % 3 == 0 else (index + 113) % count]['cell_id_hex'], **{axis+'_f64_hex': gate.fhex(value) for axis, value in zip(('x','y','z'), point)}})
        incorporate_persistent(requests, corpus["cell_geometry"])
        rows = gate.exchange(binary, requests)
        cap_requests = []
        axes = [(1.0,0.0,0.0), (-1.0,0.0,0.0), (0.0,1.0,0.0), (0.0,-1.0,0.0), (0.0,0.0,1.0), (0.0,0.0,-1.0)]
        def unit():
            point = [rng.uniform(-1, 1) for _ in range(3)]
            norm = math.sqrt(sum(value * value for value in point))
            return tuple(value / norm for value in point)
        heights = [-1.0, 0.0, 0.000000000000001, 0.5, 1.0, 1.5, 2.0, 3.0]
        for index in range(count):
            center = axes[index % 6] if index < 120 else unit()
            other_center = axes[(index // 6) % 6] if index < 120 else unit()
            height = heights[index % len(heights)] if index < 200 else rng.uniform(-0.1, 2.1)
            other_height = heights[(index // 8) % len(heights)] if index < 200 else rng.uniform(-0.1, 2.1)
            cap_requests.append({'id':str(index), 'op':'cap_geometry', 'cell_id_hex':cells[(index*17) % count]['cell_id_hex'], 'height_f64_hex':gate.fhex(height), 'other_height_f64_hex':gate.fhex(other_height), **{axis+'_f64_hex':gate.fhex(value) for axis,value in zip(('x','y','z'),center)}, **{'other_'+axis+'_f64_hex':gate.fhex(value) for axis,value in zip(('x','y','z'),other_center)}})
        incorporate_persistent(cap_requests, corpus["cap_geometry"])
        caps = gate.exchange(binary, cap_requests)
        union_requests = []
        def children(value):
            bits = int(value, 16)
            low = bits & -bits
            return [f'{bits-low+(low>>2)+(low>>1)*index:016x}' for index in range(4)]
        for index in range(count):
            root = cells[index % 6]['cell_id_hex']
            siblings = children(root)
            descendants = children(siblings[index % 4])
            mode = index % 6
            if mode == 0:
                first, other = list(reversed(siblings)) + siblings[:1], [siblings[1]]
            elif mode == 1:
                first, other = [root], [descendants[index % 4]]
            elif mode == 2:
                first, other = [], [root]
            elif mode == 3:
                first, other = [siblings[0], descendants[1]], [root]
            elif mode == 4:
                first = [cells[(index * 17 + j * 43) % count]['cell_id_hex'] for j in range(4)]
                other = [cells[(index * 23 + j * 37) % count]['cell_id_hex'] for j in range(4)]
            else:
                first, other = [root, siblings[0]], [cells[(index + 1) % 6]['cell_id_hex']]
            probe = siblings[index % 4] if index % 2 else root
            union_requests.append({'id':str(index), 'op':'cell_union', 'cell_ids_hex':first, 'other_ids_hex':other, 'cell_id_hex':probe})
        incorporate_persistent(union_requests, corpus["cell_union"])
        unions = gate.exchange(binary, union_requests)
        rect_requests = []
        for index in range(count):
            if index < 200:
                lat = [-90.0, -80.0, 0.0, 80.0, 90.0][index % 5]
                lng = [-180.0, -170.0, 0.0, 170.0, 180.0][(index // 5) % 5]
                lat_size = [0.0, 20.0, 180.0, 210.0, -1.0][(index // 25) % 5]
                lng_size = [0.0, 60.0, 180.0, 360.0, 400.0][(index // 7) % 5]
            else:
                lat, lng = rng.uniform(-90, 90), rng.uniform(-180, 180)
                lat_size, lng_size = rng.uniform(-2, 220), rng.uniform(-2, 400)
            other_lat, other_lng = rng.uniform(-90, 90), rng.uniform(-180, 180)
            other_lat_size, other_lng_size = rng.uniform(0, 200), rng.uniform(0, 400)
            point = axes[index % 6] if index < 120 else unit()
            values = {'lat':lat, 'lng':lng, 'lat_size':lat_size, 'lng_size':lng_size, 'other_lat':other_lat, 'other_lng':other_lng, 'other_lat_size':other_lat_size, 'other_lng_size':other_lng_size, **dict(zip(('x','y','z'),point))}
            rect_requests.append({'id':str(index), 'op':'rect_geometry', 'cell_id_hex':cells[(index*11) % count]['cell_id_hex'], **{key+'_f64_hex':gate.fhex(value) for key,value in values.items()}})
        incorporate_persistent(rect_requests, corpus["rect_geometry"])
        rects = gate.exchange(binary, rect_requests)
        invalid = [
            (dict(requests[0], cell_id_hex='0000000000000000'), 'invalid_cell_id_hex', '@s2geo.CellId::from_raw(0UL) is Err(@s2geo.S2Error::InvalidCellId)'),
            (dict(union_requests[0], cell_ids_hex=['0000000000000000']), 'invalid_cell_id_hex', '@s2geo.CellId::from_raw(0UL) is Err(@s2geo.S2Error::InvalidCellId)'),
            (dict(cap_requests[0], x_f64_hex=gate.fhex(2.0), y_f64_hex=gate.fhex(0.0), z_f64_hex=gate.fhex(0.0)), 'invalid_point', '@s2geo.Cap::from_point(@s2geo.Point3::new(2.0, 0.0, 0.0).unwrap()) is Err(@s2geo.S2Error::InvalidPoint)'),
            (dict(cap_requests[0], height_f64_hex='7ff8000000000000'), 'non_finite_coordinate', '@s2geo.Cap::from_center_height(@s2geo.Point3::new(1.0, 0.0, 0.0).unwrap(), 0x7ff8000000000000UL.reinterpret_as_double()) is Err(@s2geo.S2Error::NonFinite)'),
            (dict(rect_requests[0], lat_f64_hex=gate.fhex(91.0)), 'coordinate_out_of_range', '@s2geo.LatLng::from_degrees(91.0, 0.0) is Err(@s2geo.S2Error::LatitudeOutOfRange)'),
            (dict(rect_requests[0], lng_f64_hex=gate.fhex(181.0)), 'coordinate_out_of_range', '@s2geo.LatLng::from_degrees(0.0, 181.0) is Err(@s2geo.S2Error::LongitudeOutOfRange)'),
            (dict(requests[0], x_f64_hex=gate.fhex(0.0), y_f64_hex=gate.fhex(0.0), z_f64_hex=gate.fhex(0.0)), 'zero_vector', '@s2geo.Point3::new(0.0, 0.0, 0.0) is Err(@s2geo.S2Error::ZeroVector)'),
            (dict(cap_requests[0], other_x_f64_hex=gate.fhex(0.0), other_y_f64_hex=gate.fhex(0.0), other_z_f64_hex=gate.fhex(0.0)), 'invalid_point', '@s2geo.Cap::from_point(@s2geo.Point3::new(0.5, 0.0, 0.0).unwrap()) is Err(@s2geo.S2Error::InvalidPoint)'),
        ]
        invalid_requests = [dict(request, id=f'invalid{index}') for index, (request, _, _) in enumerate(invalid)]
        invalid_rows = gate.exchange(binary, invalid_requests, allow_errors=True)
        verify_invalid_responses(invalid_rows, [expected for _, expected, _ in invalid])
        source = '\n\n'.join(emit_cell(index, request, row) for index, (request, row) in enumerate(zip(requests, rows)))
        source += '\n\n' + '\n\n'.join(emit_cap(index, request, row) for index, (request, row) in enumerate(zip(cap_requests, caps)))
        source += '\n\n' + '\n\n'.join(emit_union(index, request, row) for index, (request, row) in enumerate(zip(union_requests, unions)))
        source += '\n\n' + '\n\n'.join(emit_rect(index, request, row) for index, (request, row) in enumerate(zip(rect_requests, rects)))
        extra_invalid = [
            '@s2geo.NormalizedCellUnion::from_cell_ids([@s2geo.CellId::from_face(0).unwrap()]).denormalize(-1, 1) is Err(@s2geo.S2Error::InvalidLevel)',
            '@s2geo.NormalizedCellUnion::from_cell_ids([@s2geo.CellId::from_face(0).unwrap()]).denormalize(0, 0) is Err(@s2geo.S2Error::InvalidLevel)',
            '@s2geo.NormalizedCellUnion::from_cell_ids([@s2geo.CellId::from_face(0).unwrap()]).denormalize(9, 1) is Err(@s2geo.S2Error::ResourceLimit)',
        ]
        source += '\n\n///|\ntest "s2diff_l2_invalid_inputs" {\n' + '\n'.join('  assert_true(' + expression + ')' for expression in [entry[2] for entry in invalid] + extra_invalid) + '\n}\n'
        try:
            gate.GENERATED.write_text(source)
            failures = []
            for target in targets:
                run = subprocess.run(['moon', 'test', '--target', target, '--filter', 's2diff_l2_*'], cwd=gate.ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                if gate.valid_test_summary(run.returncode, run.stdout, 4 * count + 1):
                    print(f'{target}: cell_geometry {count}/{count}; cap_geometry {count}/{count}; cell_union {count}/{count}; rect_geometry {count}/{count}; invalid {len(invalid) + len(extra_invalid)}/{len(invalid) + len(extra_invalid)} passed', flush=True)
                else:
                    failures.append(target)
                    print(f'{target}: exit={run.returncode}\n{run.stdout}', flush=True)
            print(f'L2 seed={seed} upstream={gate.EXPECTED_SHA} requests={len(cell_requests)+len(requests)+len(cap_requests)+len(union_requests)+len(rect_requests)+len(invalid_requests)} responses={len(cells)+len(rows)+len(caps)+len(unions)+len(rects)+len(invalid_rows)} opcodes=face_pos_level,cell_geometry,cap_geometry,cell_union,rect_geometry persistent={sum(map(len, corpus.values()))}', flush=True)
            if failures:
                raise RuntimeError('L2 target failures: ' + ','.join(failures))
        finally:
            gate.GENERATED.unlink(missing_ok=True)
    gate.require_l2_coverage(row['op'] for group in (requests, cap_requests, union_requests, rect_requests) for row in group)
