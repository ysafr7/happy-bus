#!/usr/bin/env python3
"""Copies the island map pieces (Design/map, artifact "Happy Bus: карта островов") into Design/svg:
map_islands (the map picture), map_bus, map_depot and the ten badges badge_<id>.

The level art per place (panoramas bd_<id>, stations, stops, roadside objects) comes straight from the
artifact "Happy Bus: уровни по локациям" and lives in Design/svg as it is.

Run from the repository root:  python3 Tools/make_locations.py && swift Tools/build_assets.swift
"""
from pathlib import Path

SRC = Path("Design/map")
OUT = Path("Design/svg")
PLACES = ["village", "london", "new_york", "snow_forest", "kyiv", "malaga", "safari", "italy", "france", "japan"]


def copy(src, dst):
    (OUT / f"{dst}.svg").write_text((SRC / f"{src}.svg").read_text())


for place in PLACES:
    copy(f"badge_{place}", f"badge_{place}")
copy("islands_background", "map_islands")
copy("bus", "map_bus")
copy("depot_icon", "map_depot")
print("map pieces copied")
