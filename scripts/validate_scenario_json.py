# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
"""Fail-closed validation of the four scenario output contracts."""
import json
import re
import sys


def _pairs(items):
    result = {}
    for key, value in items:
        if key in result:
            raise ValueError(f'duplicate key: {key}')
        result[key] = value
    return result


def validate(name, data):
    obj = json.loads(data, object_pairs_hook=_pairs,
                     parse_constant=lambda x: (_ for _ in ()).throw(ValueError(x)))
    if not isinstance(obj, dict):
        raise ValueError('expected object')
    common = {'cell_id_hex', 'token'}
    schemas = {
        'minimal': {'covered'},
        's1_viewport_dateline': {'false_negatives', 'valid_cover', 'normal_cells', 'extreme_cells'},
        's2_cap_radius_search': {'missed_ids', 'top_k_matches', 'invalid_rejected', 'matches'},
        's3_multi_res_rollup': {'weight_conserved', 'set_identities_ok', 'total_weight'},
    }
    kind = name.rsplit('/', 1)[-1]
    if kind not in schemas or set(obj) != common | schemas[kind]:
        raise ValueError('unknown scenario or unexpected fields')
    hex_id, token = obj['cell_id_hex'], obj['token']
    if not isinstance(hex_id, str) or not re.fullmatch(r'[0-9a-f]{16}', hex_id):
        raise ValueError('invalid CellId hex')
    if not isinstance(token, str) or token != (hex_id.rstrip('0') or '0'):
        raise ValueError('token does not match CellId')
    def yes(key):
        if obj[key] is not True:
            raise ValueError(f'{key} must be true')
    def integer(key, minimum):
        if type(obj[key]) is not int or obj[key] < minimum:
            raise ValueError(f'{key} must be an integer >= {minimum}')
    if kind == 'minimal':
        yes('covered')
    elif kind == 's1_viewport_dateline':
        integer('false_negatives', 0)
        if obj['false_negatives'] != 0:
            raise ValueError('false negatives')
        integer('normal_cells', 1)
        integer('extreme_cells', 9)
        yes('valid_cover')
    elif kind == 's2_cap_radius_search':
        if obj['missed_ids'] != []:
            raise ValueError('missed IDs')
        integer('matches', 1)
        yes('top_k_matches')
        yes('invalid_rejected')
    else:
        yes('weight_conserved')
        yes('set_identities_ok')
        integer('total_weight', 1)


if __name__ == '__main__':
    validate(sys.argv[1], sys.argv[2])
    print(f'{sys.argv[1]}: default and JSON PASS')
