#!/usr/bin/env python3
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
import unittest
import importlib.util
from pathlib import Path
spec = importlib.util.spec_from_file_location("render_svg_assets", Path(__file__).with_name("render-svg-assets.py"))
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
polygon_parts = module.polygon_parts


class PolygonPartsTest(unittest.TestCase):
    def test_seam_only_intersection_is_not_a_polygon(self):
        vertices = [(0, 180), (10, 180), (10, -170), (0, -170)]
        self.assertEqual(polygon_parts(vertices, 165, 180), [])
        self.assertTrue(polygon_parts(vertices, -180, -165))


if __name__ == '__main__':
    unittest.main()
