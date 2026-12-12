# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
import json
import unittest

from validate_scenario_json import validate


class ScenarioSchemaTest(unittest.TestCase):
    def test_valid_and_invalid_s1(self):
        data = {'cell_id_hex': '1000000000000000', 'token': '1',
                'false_negatives': 0, 'valid_cover': True,
                'normal_cells': 16, 'extreme_cells': 100}
        validate('s1_viewport_dateline', json.dumps(data))
        for key, value in [('false_negatives', False), ('false_negatives', 1),
                           ('valid_cover', 1), ('cell_id_hex', '100000000000000A'),
                           ('token', '100'), ('extreme_cells', 8)]:
            bad = dict(data, **{key: value})
            with self.subTest(key=key, value=value), self.assertRaises(ValueError):
                validate('s1_viewport_dateline', json.dumps(bad))

    def test_missing_extra_and_duplicate_fields_fail(self):
        good = '{"cell_id_hex":"1000000000000000","token":"1","covered":true}'
        validate('minimal', good)
        for bad in [good.replace(',"covered":true', ''),
                    good[:-1] + ',"extra":0}',
                    good[:-1] + ',"covered":true}']:
            with self.assertRaises(ValueError):
                validate('minimal', bad)

    def test_other_gates_fail_closed(self):
        base = {'cell_id_hex': '1000000000000000', 'token': '1'}
        s2 = dict(base, missed_ids=[], top_k_matches=True, invalid_rejected=True, matches=1)
        s3 = dict(base, weight_conserved=True, set_identities_ok=True, total_weight=1)
        for name, data, key, value in [('s2_cap_radius_search', s2, 'missed_ids', [1]),
                                       ('s2_cap_radius_search', s2, 'invalid_rejected', False),
                                       ('s3_multi_res_rollup', s3, 'weight_conserved', False),
                                       ('s3_multi_res_rollup', s3, 'set_identities_ok', False)]:
            validate(name, json.dumps(data))
            with self.assertRaises(ValueError):
                validate(name, json.dumps(dict(data, **{key: value})))


if __name__ == '__main__':
    unittest.main()
