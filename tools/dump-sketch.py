#!/usr/bin/env python3
"""Print the layer tree of a .sketch file with the numbers needed to redraw it in code.

Usage: python3 tools/dump-sketch.py "Siri Timer.sketch" [--origin "Thick Silver Rim"]

A .sketch file is a zip of JSON. For every layer this prints its frame, fills
(solid or gradient stops), borders, shadows, corner radii, text font/color, and
for rotated or flipped shapes the final vertex positions. With --origin, the
frames and vertices are also given relative to that layer's top-left corner,
which is how WidgetLayout.widget in Design.swift is expressed.

Standard library only.
"""
import json
import math
import sys
import zipfile


def color(c):
    return "#%02X%02X%02X@%.2f" % (round(c["red"] * 255), round(c["green"] * 255), round(c["blue"] * 255), c["alpha"])


def point(s):
    x, y = s.strip("{}").split(",")
    return float(x), float(y)


def style_lines(layer):
    style = layer.get("style") or {}
    out = []
    for kind in ("fills", "borders", "shadows", "innerShadows"):
        for item in style.get(kind) or []:
            if not item.get("isEnabled"):
                continue
            gradient = item.get("gradient")
            if item.get("fillType") == 1 and gradient:
                stops = ", ".join("%s at %.2f" % (color(s["color"]), s["position"]) for s in gradient["stops"])
                out.append("%s: gradient %s -> %s [%s]" % (kind, gradient["from"], gradient["to"], stops))
            else:
                extra = ""
                if "thickness" in item:  # position: 0 center, 1 inside, 2 outside
                    extra = " width=%g position=%s" % (item["thickness"], item.get("position"))
                if "blurRadius" in item:  # Sketch offsets are y-down: negative offsetY = shadow above
                    extra = " blur=%g offset=(%g, %g)" % (item["blurRadius"], item["offsetX"], item["offsetY"])
                out.append("%s: %s%s" % (kind, color(item["color"]), extra))
    opacity = (style.get("contextSettings") or {}).get("opacity", 1)
    if opacity != 1:
        out.append("opacity: %g" % opacity)
    radii = {p.get("cornerRadius") for p in layer.get("points", []) if p.get("cornerRadius")}
    if radii:
        out.append("corner radius: %s" % ", ".join("%g" % r for r in sorted(radii)))
    if "booleanOperation" in layer and layer["booleanOperation"] >= 0 and layer["_class"] != "shapeGroup":
        ops = {0: "union", 1: "subtract", 2: "intersect", 3: "difference"}
        out.append("boolean with siblings below: %s" % ops.get(layer["booleanOperation"], layer["booleanOperation"]))
    if layer["_class"] == "text":
        attrs = layer["attributedString"]["attributes"][0]["attributes"]
        font = attrs["MSAttributedStringFontAttribute"]["attributes"]
        out.append("text %r: %s %g, %s" % (layer["attributedString"]["string"], font["name"], font["size"],
                                           color(attrs["MSAttributedStringColorAttribute"])))
    return out


def vertices(layer, offset):
    """Absolute vertex positions of a path, applying flips and rotation about the frame center."""
    f = layer["frame"]
    cx, cy = f["x"] + f["width"] / 2, f["y"] + f["height"] / 2
    angle = math.radians(-layer.get("rotation", 0))
    result = []
    for p in layer.get("points", []):
        u, v = point(p["point"])
        x, y = f["x"] + u * f["width"], f["y"] + v * f["height"]
        if layer.get("isFlippedHorizontal"):
            x = 2 * cx - x
        if layer.get("isFlippedVertical"):
            y = 2 * cy - y
        dx, dy = x - cx, y - cy
        rx = cx + dx * math.cos(angle) - dy * math.sin(angle)
        ry = cy + dx * math.sin(angle) + dy * math.cos(angle)
        result.append((rx + offset[0], ry + offset[1]))
    return result


def find(layer, name, offset=(0, 0)):
    """Find a layer by name; returns (layer, absolute origin)."""
    f = layer.get("frame", {})
    here = (offset[0] + f.get("x", 0), offset[1] + f.get("y", 0)) if layer["_class"] not in ("page",) else offset
    if layer.get("name") == name:
        return layer, here
    for child in layer.get("layers", []):
        hit = find(child, name, here if layer["_class"] not in ("page", "artboard") else
                   ((0, 0) if layer["_class"] == "artboard" else offset))
        if hit:
            return hit
    return None


def walk(layer, depth, parent_origin, origin):
    f = layer.get("frame", {})
    is_container = layer["_class"] in ("page", "artboard")
    absolute = (parent_origin[0] + f.get("x", 0), parent_origin[1] + f.get("y", 0))
    pad = "  " * depth
    line = "%s%s %r  frame %g,%g %gx%g" % (pad, layer["_class"], layer.get("name"), f.get("x", 0), f.get("y", 0),
                                           f.get("width", 0), f.get("height", 0))
    if origin and not is_container:
        line += "  (rel. origin %g,%g)" % (absolute[0] - origin[0], absolute[1] - origin[1])
    if layer.get("rotation"):
        line += "  rotation %g" % layer["rotation"]
    if layer.get("isFlippedHorizontal") or layer.get("isFlippedVertical"):
        line += "  flipped %s%s" % ("H" if layer.get("isFlippedHorizontal") else "",
                                    "V" if layer.get("isFlippedVertical") else "")
    print(line)
    for s in style_lines(layer):
        print(pad + "    " + s)
    if layer["_class"] in ("triangle", "shapePath") or layer.get("rotation") or \
            layer.get("isFlippedHorizontal") or layer.get("isFlippedVertical"):
        rel = (parent_origin[0] - origin[0], parent_origin[1] - origin[1]) if origin else parent_origin
        pts = vertices(layer, rel)
        if pts and layer["_class"] != "rectangle":
            print(pad + "    vertices: " + ", ".join("(%.1f, %.1f)" % p for p in pts))
    # Children of artboards and pages are positioned relative to the artboard.
    child_origin = (0, 0) if is_container else absolute
    for child in layer.get("layers", []):
        walk(child, depth + 1, child_origin, origin)


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    origin_name = sys.argv[sys.argv.index("--origin") + 1] if "--origin" in sys.argv else None
    with zipfile.ZipFile(sys.argv[1]) as archive:
        print("Sketch app version:", json.loads(archive.read("meta.json"))["appVersion"])
        for name in archive.namelist():
            if not (name.startswith("pages/") and name.endswith(".json")):
                continue
            page = json.loads(archive.read(name))
            origin = None
            if origin_name:
                hit = find(page, origin_name)
                if not hit:
                    sys.exit("No layer named %r" % origin_name)
                origin = hit[1]
                print("Origin: %r at %g,%g (artboard coordinates)" % (origin_name, origin[0], origin[1]))
            walk(page, 0, (0, 0), origin)


if __name__ == "__main__":
    main()
