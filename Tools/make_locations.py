#!/usr/bin/env python3
"""Builds the per-location game art from the map design (Design/map, artifact "Happy Bus: карта островов").

For every location scene loc_<id>.svg (844×390, a flat panorama with sky, landmarks and a road) it writes
into Design/svg:
  land_<id>.svg         the landmarks without sky, sun, clouds and road; below the road's top (y 316) the
                        scene's ground colour fills the rest. The game scrolls it as the far background layer.
  sky_<id>.svg          (night only) stars and moon, a layer that stays put.
  ground_fill_<id>.svg  the earth tile under the road, recoloured.
  road_edge_<id>.svg    the tufts along the road's top edge, recoloured.
It also copies the map pieces: map_islands, map_bus, badge_<id>.

Run from the repository root:  python3 Tools/make_locations.py && swift Tools/build_assets.swift
"""
import re
import xml.etree.ElementTree as ET
from pathlib import Path

SRC = Path("Design/map")
OUT = Path("Design/svg")
NS = "http://www.w3.org/2000/svg"
ET.register_namespace("", NS)

ROAD_TOP = 316
SUNS = {"#FFE27A", "#FFC93C", "#FF6B5B", "#FFB25C"}

# Ground under the road (tile colour, dot colour; the light dots get the tufts' colour) and road-edge tufts, taken from each scene's bottom band.
THEMES = {
    "village":     None,  # the original green tiles
    "japan":       None,
    "london":      ("#B9B3CC", "#A69FBD", "#7DCF5A"),
    "new_york":    ("#4A3F6B", "#3E3466", "#4E9A3A"),
    "snow_forest": ("#F4FAFF", "#DCEBF7", "#FFFFFF"),
    "kyiv":        ("#BDB2A2", "#9C9284", "#7DCF5A"),
    "malaga":      ("#F2D9A6", "#E3C68A", "#E9D08F"),
    "safari":      ("#E9C46A", "#D9B04F", "#D9B04F"),
    "italy":       ("#D9C9A3", "#C8B68C", "#7DCF5A"),
    "france":      ("#C9C2E8", "#B6AEDA", "#7DCF5A"),
}


def light(hex_colour):
    """A lighter shade of a colour, for the small highlight dots in the ground."""
    v = [int(hex_colour[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{min(255, c + (255 - c) // 3):02X}" for c in v)


def tag(el):
    return el.tag.split("}")[1]


def is_cloud(el):
    return tag(el) == "path" and "q16 -24 40 -10" in el.get("d", "")


def is_sun(el):
    return (tag(el) == "circle" and float(el.get("r", 0)) >= 25 and float(el.get("cy", 999)) < 150
            and el.get("fill") in SUNS)


def is_night_sky(el, sky):
    """Stars (tiny circles high up) and the moon (two big circles, the second one in sky colour)."""
    if tag(el) != "circle":
        return False
    r, cy = float(el.get("r", 0)), float(el.get("cy", 999))
    if r <= 3 and cy < 200:
        return True
    return r >= 20 and cy < 120 and el.get("fill") in {"#FFF4C2", sky}


def road_start(kids):
    for i, el in enumerate(kids):
        if tag(el) == "rect" and float(el.get("width", 0)) >= 844 and float(el.get("y", 0)) >= 290:
            return i
    raise SystemExit("no road band found")


def write(root, name, height):
    root.set("viewBox", f"0 0 844 {height}")
    root.set("width", "844")
    root.set("height", str(height))
    ET.ElementTree(root).write(OUT / f"{name}.svg", encoding="unicode")


def make_land(lid):
    src = ET.parse(SRC / f"loc_{lid}.svg").getroot()
    kids = list(src)
    sky = kids[0].get("fill")
    cut = road_start(kids)
    land = ET.Element(f"{{{NS}}}svg")
    night = ET.Element(f"{{{NS}}}svg")
    has_night = lid == "new_york"
    for i, el in enumerate(kids):
        if tag(el) == "defs":
            land.append(el)
            continue
        if i == 0 or i >= cut or is_cloud(el) or is_sun(el):
            continue
        if has_night and is_night_sky(el, sky):
            night.append(el)
            continue
        land.append(el)
    ET.SubElement(land, f"{{{NS}}}rect", x="0", y=str(ROAD_TOP), width="844", height=str(390 - ROAD_TOP),
                  fill=kids[cut].get("fill"))
    write(land, f"land_{lid}", 390)
    if has_night:
        write(night, f"sky_{lid}", ROAD_TOP)
    return sky


def recolour(src, dst, mapping):
    text = (OUT / f"{src}.svg").read_text()
    for a, b in mapping.items():
        text = re.sub(a, b, text, flags=re.I)
    (OUT / f"{dst}.svg").write_text(text)


def main():
    skies = {}
    for lid, theme in THEMES.items():
        skies[lid] = make_land(lid)
        if theme:
            ground, dots, tufts = theme
            recolour("ground_fill", f"ground_fill_{lid}", {"#6CC24A": ground, "#5DB33D": dots, "#7DCF5A": light(ground)})
            recolour("road_grass_edge", f"road_edge_{lid}", {"#7DCF5A": tufts})
        (OUT / f"badge_{lid}.svg").write_text((SRC / f"badge_{lid}.svg").read_text())
    (OUT / "map_islands.svg").write_text((SRC / "islands_background.svg").read_text())
    (OUT / "map_bus.svg").write_text((SRC / "bus.svg").read_text())
    (OUT / "map_depot.svg").write_text((SRC / "depot_icon.svg").read_text())
    for lid, sky in skies.items():
        print(f"{lid:12} sky {sky}")


main()
