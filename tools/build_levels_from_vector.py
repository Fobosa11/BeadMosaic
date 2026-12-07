#!/usr/bin/env python3
"""Build the ten bundled levels from the owner's vector contour sheet.

The SVG is a single compound Inkscape path made of 251 closed subpaths arranged
as a 5 x 2 sheet. Every subpath is a clean color region (some are inner details).
This tool groups the subpaths by object, scales them over the raster reference
to recover the intended colors, and emits one normalised JSON level per object.

Runtime code has no Python or svgpathtools dependency. This is an authoring tool.
"""

from __future__ import annotations

import json
import math
import re
from dataclasses import dataclass
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from shapely.geometry import MultiPolygon, Polygon
from shapely.ops import unary_union
from svgpathtools import Line, parse_path
from level_palette import assign_high_contrast_palette

ROOT = Path(__file__).resolve().parents[1]
SVG = ROOT / "docs" / "reference" / "contours-vector.svg"
RASTER = ROOT / "docs" / "reference" / "bead_patterns.jpg"
OUT_DIR = ROOT / "docs" / "reference" / "vector_levels"
DEBUG_DIR = ROOT / "docs" / "reference" / "vector_levels" / "preview"
DESIGN_SIZE = 900.0
ART_MARGIN = 40.0

FAMILY_COLORS = {
    "red": "#e02b3a",
    "orange": "#f28a22",
    "yellow": "#f5d22e",
    "green": "#25b04c",
    "teal": "#15b5a4",
    "cyan": "#38c7e7",
    "sky": "#77c9f0",
    "blue": "#1e60bd",
    "periwinkle": "#7d95f4",
    "purple": "#8d45cd",
    "magenta": "#d43cb0",
    "pink": "#f47ba1",
    "rose": "#f5aec3",
    "cream": "#f8f0e2",
    "tan": "#e7c093",
    "brown": "#925b37",
}
INK_COLOR = "#1e2029"
BG_BGR = np.array([249.0, 233.0, 216.0], np.float32)

FAMILY_NAMES = list(FAMILY_COLORS.keys())
FAMILY_RGB = np.array([[int(color.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)] for color in FAMILY_COLORS.values()], np.float32)
FAMILY_BGR = FAMILY_RGB[:, ::-1].copy()
FAMILY_LAB = np.array([cv2.cvtColor(color.reshape(1, 1, 3).astype(np.uint8), cv2.COLOR_BGR2LAB).reshape(3) for color in FAMILY_BGR], np.float32)

TITLES = [
    "Butterfly", "Watermelon", "Cat", "Balloon", "Rocket",
    "Strawberry", "Sun", "Cupcake", "Fish", "Mushroom",
]
SUBTITLES = [
    "Four jewelled wings and a tiny dark body.",
    "A cool slice with a bright green rind.",
    "A warm little face with pink ears.",
    "A striped balloon, basket and a pocket of sky.",
    "A toy rocket with a warm flame and a blue porthole.",
    "A bright berry with a crown of green leaves.",
    "A warm smiling sun with orange rays.",
    "Pink frosting, a golden wrapper and sugar sprinkles.",
    "A tropical fish in blue, yellow and tangerine.",
    "A red toadstool with cream spots and a little door.",
]
SEEDS = [11001, 23002, 34003, 45004, 56005, 67006, 78007, 89008, 90009, 100010]
BEAD_RADII = [11.1, 12.3, 16.0, 11.6, 10.0, 12.3, 12.5, 12.4, 12.1, 13.6]

# Raster object order (top row, then bottom row) measured from the reference.
RASTER_BOXES = [
    (50, 333, 467, 373), (502, 329, 348, 386), (857, 341, 411, 362),
    (1292, 308, 348, 448), (1681, 314, 316, 497),
    (64, 1541, 328, 420), (421, 1543, 411, 417), (848, 1543, 358, 418),
    (1224, 1563, 395, 377), (1631, 1553, 391, 399),
]


@dataclass
class Shape:
    index: int
    polygon: Polygon
    vector_points: list[tuple[float, float]]
    area: float
    family: str | None = None
    color: str | None = None
    ink: bool = False


def flatten_subpath(subpath) -> list[tuple[float, float]]:
    points: list[tuple[float, float]] = []
    for segment in subpath:
        count = 1 if isinstance(segment, Line) else 12
        for step in range(count):
            point = segment.point(step / float(count))
            item = (float(point.real), float(point.imag))
            if not points or abs(points[-1][0] - item[0]) + abs(points[-1][1] - item[1]) > 0.001:
                points.append(item)
    if len(points) > 2 and abs(points[0][0] - points[-1][0]) + abs(points[0][1] - points[-1][1]) < 0.01:
        points.pop()
    return points


def clean_polygon(points: list[tuple[float, float]]) -> Polygon | None:
    if len(points) < 3:
        return None
    polygon = Polygon(points)
    if not polygon.is_valid:
        polygon = polygon.buffer(0)
    if isinstance(polygon, MultiPolygon):
        if polygon.is_empty:
            return None
        polygon = max(polygon.geoms, key=lambda item: item.area)
    if polygon.geom_type != "Polygon" or polygon.area < 0.004:
        return None
    polygon = polygon.simplify(0.02, preserve_topology=True)
    if polygon.is_empty or polygon.area < 0.004:
        return None
    return polygon


def read_vector_objects() -> dict[tuple[int, int], list[Shape]]:
    text = SVG.read_text(encoding="utf-8", errors="replace")
    path_match = re.search(r'\bd="([^"]*)"', text, re.S)
    if path_match is None:
        raise SystemExit("No path in vector contour SVG")
    path = parse_path(path_match.group(1))
    groups: dict[tuple[int, int], list[Shape]] = {}
    for index, subpath in enumerate(path.continuous_subpaths()):
        points = flatten_subpath(subpath)
        polygon = clean_polygon(points)
        if polygon is None:
            continue
        center = polygon.representative_point()
        column = min(range(5), key=lambda i: abs(center.x - (18 + i * 31 + 15.5)))
        row = 0 if center.y < 140 else 1
        shape = Shape(index, polygon, points, polygon.area)
        groups.setdefault((row, column), []).append(shape)
    return groups


def raster_crop(object_index: int, image: np.ndarray) -> tuple[np.ndarray, np.ndarray, tuple[int, int, int, int]]:
    x, y, w, h = RASTER_BOXES[object_index]
    pad = 20
    x0, y0 = max(0, x - pad), max(0, y - pad)
    x1, y1 = min(image.shape[1], x + w + pad), min(image.shape[0], y + h + pad)
    crop = image[y0:y1, x0:x1]
    bg = image[10, 10].astype(np.float32)
    distance = np.linalg.norm(image.astype(np.float32) - bg, axis=2)
    raw = (distance > 25).astype(np.uint8)
    closed = cv2.morphologyEx(raw, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(closed, 8)
    # Find the component nearest to the expected center.
    expected = np.array([x + w * 0.5, y + h * 0.5])
    best = None
    best_distance = 1e18
    for i in range(1, count):
        if stats[i, cv2.CC_STAT_AREA] < 5000:
            continue
        cx = stats[i, cv2.CC_STAT_LEFT] + stats[i, cv2.CC_STAT_WIDTH] * 0.5
        cy = stats[i, cv2.CC_STAT_TOP] + stats[i, cv2.CC_STAT_HEIGHT] * 0.5
        d = float((np.array([cx, cy]) - expected) @ (np.array([cx, cy]) - expected))
        if d < best_distance:
            best_distance = d
            best = i
    if best is None:
        raise RuntimeError("Could not find raster object")
    mask = (labels[y0:y1, x0:x1] == best).astype(np.uint8)
    return crop, mask, (x, y, w, h)


def object_union_bounds(shapes: list[Shape]) -> tuple[float, float, float, float]:
    return (
        min(shape.polygon.bounds[0] for shape in shapes),
        min(shape.polygon.bounds[1] for shape in shapes),
        max(shape.polygon.bounds[2] for shape in shapes),
        max(shape.polygon.bounds[3] for shape in shapes),
    )


def geometry_mask(geometry, crop: np.ndarray, object_mask: np.ndarray,
                  vector_bounds: tuple[float, float, float, float]) -> tuple[np.ndarray, int, int]:
    vx0, vy0, vx1, vy1 = vector_bounds
    ch, cw = crop.shape[:2]

    def to_raster(points):
        return np.array([
            [int(round((x - vx0) / max(vx1 - vx0, 1e-6) * cw)),
             int(round((y - vy0) / max(vy1 - vy0, 1e-6) * ch))]
            for x, y in points
        ], np.int32)

    mask = np.zeros((ch, cw), np.uint8)
    polygons = []
    if geometry.geom_type == "Polygon":
        polygons = [geometry]
    elif geometry.geom_type == "MultiPolygon":
        polygons = list(geometry.geoms)
    for polygon in polygons:
        exterior = [(float(x), float(y)) for x, y in list(polygon.exterior.coords)[:-1]]
        if len(exterior) >= 3:
            cv2.fillPoly(mask, [to_raster(exterior)], 255)
        for interior in polygon.interiors:
            hole = [(float(x), float(y)) for x, y in list(interior.coords)[:-1]]
            if len(hole) >= 3:
                cv2.fillPoly(mask, [to_raster(hole)], 0)
    mask = cv2.bitwise_and(mask, object_mask)
    return mask, 0, 0


def classify_shape(
    shape: Shape,
    visible: Polygon | MultiPolygon,
    crop: np.ndarray,
    object_mask: np.ndarray,
    vector_bounds: tuple[float, float, float, float],
    has_children: bool,
) -> tuple[str | None, str | None, bool]:
    vx0, vy0, vx1, vy1 = vector_bounds
    if not has_children:
        # Leaf regions have no children, so the representative point is a clean
        # interior sample. This avoids blending in the neighbouring outlines.
        center = shape.polygon.representative_point()
        px = int(round((center.x - vx0) / max(vx1 - vx0, 1e-6) * crop.shape[1]))
        py = int(round((center.y - vy0) / max(vy1 - vy0, 1e-6) * crop.shape[0]))
        radius = 2 if shape.area < 25.0 else 4
        x0, y0 = max(0, px - radius), max(0, py - radius)
        x1, y1 = min(crop.shape[1], px + radius + 1), min(crop.shape[0], py + radius + 1)
        patch_mask = object_mask[y0:y1, x0:x1]
        if int(cv2.countNonZero(patch_mask)) == 0:
            return None, None, False
        pixels = crop[y0:y1, x0:x1][patch_mask > 0].astype(np.float32)
        if len(pixels) == 0:
            return None, None, False
        hsv = cv2.cvtColor(pixels.reshape(-1, 1, 3).astype(np.uint8), cv2.COLOR_BGR2HSV).reshape(-1, 3).astype(np.float32)
        bg_distance = np.linalg.norm(pixels - BG_BGR, axis=1)
        valid = (hsv[:, 2] >= 25) & (bg_distance > 20.0)
        if int(valid.sum()) < 1:
            return None, None, True
        selected = pixels[valid]
    else:
        mask, _, _ = geometry_mask(visible, crop, object_mask, vector_bounds)
        ys, xs = np.where(mask > 0)
        if len(xs) == 0:
            return None, None, False
        pixels = crop[ys, xs].astype(np.float32)
        hsv = cv2.cvtColor(pixels.reshape(-1, 1, 3).astype(np.uint8), cv2.COLOR_BGR2HSV).reshape(-1, 3).astype(np.float32)
        bg_distance = np.linalg.norm(pixels - BG_BGR, axis=1)
        valid = (hsv[:, 2] >= 58) & (bg_distance > 25.0)
        if int(valid.sum()) < 1:
            return None, None, True
        selected = pixels[valid]

    hsv = cv2.cvtColor(selected.reshape(-1, 1, 3).astype(np.uint8), cv2.COLOR_BGR2HSV).reshape(-1, 3).astype(np.float32)
    representative = np.median(selected, axis=0)
    median_hsv = cv2.cvtColor(representative.reshape(1, 1, 3).astype(np.uint8), cv2.COLOR_BGR2HSV).reshape(-1, 3)[0]
    if float(median_hsv[2]) < 105.0 and float(median_hsv[1]) < 120.0 and shape.area < 22.0:
        return None, None, True
    representative_lab = cv2.cvtColor(representative.reshape(1, 1, 3).astype(np.uint8), cv2.COLOR_BGR2LAB).reshape(3).astype(np.float32)
    distances = ((representative_lab[None, :] - FAMILY_LAB) ** 2).sum(axis=1)
    family_index = int(distances.argmin())
    family = FAMILY_NAMES[family_index]
    return family, FAMILY_COLORS[family], False


def build_level(object_index: int, shapes: list[Shape], image: np.ndarray) -> dict | None:
    crop, object_mask, _ = raster_crop(object_index, image)
    vector_bounds = object_union_bounds(shapes)
    children: dict[int, list[Shape]] = {shape.index: [] for shape in shapes}
    for parent in shapes:
        for child in shapes:
            if child is parent or child.area >= parent.area:
                continue
            if parent.polygon.contains(child.polygon.representative_point()):
                children[parent.index].append(child)

    for shape in shapes:
        child_shapes = children[shape.index]
        visible = shape.polygon
        if child_shapes:
            visible = shape.polygon.difference(unary_union([child.polygon for child in child_shapes]))
        if visible.is_empty or visible.area < 0.01:
            continue
        # A thin wrapper around many children is an outline/silhouette shell,
        # not a colour region. Child outlines already describe that boundary.
        if len(child_shapes) >= 3 and visible.area < shape.area * 0.30:
            continue
        family, color, is_ink = classify_shape(
            shape, visible, crop, object_mask, vector_bounds, bool(child_shapes)
        )
        if is_ink and child_shapes:
            continue
        shape.family = family
        shape.color = color
        shape.ink = is_ink
    kept = [shape for shape in shapes if shape.ink or shape.color is not None]
    if not kept:
        return None

    # A few semantic corrections keep the clean vector sheet faithful to the
    # raster palette where a subpath is too small or too close to an outline for
    # reliable point sampling.
    bx0, by0, bx1, by1 = object_union_bounds(kept)
    span_x = max(1e-6, bx1 - bx0)
    span_y = max(1e-6, by1 - by0)
    for shape in kept:
        if shape.ink:
            if object_index == 0:
                shape.ink = False
                shape.family = "blue"
                shape.color = FAMILY_COLORS["blue"]
            if object_index == 9:
                point = shape.polygon.representative_point()
                ry = (point.y - by0) / span_y
                if ry < 0.52:
                    shape.ink = False
                    shape.family = "cream"
                    shape.color = FAMILY_COLORS["cream"]
            continue
        point = shape.polygon.representative_point()
        rx = (point.x - bx0) / span_x
        ry = (point.y - by0) / span_y
        if object_index == 2 and shape.area < 8.0 and 0.52 < ry < 0.66 and (rx < 0.43 or rx > 0.57):
            shape.ink = True
            shape.color = None
            shape.family = None
            continue
        if object_index == 2 and shape.area < 8.0 and 0.70 < ry < 0.82 and 0.38 < rx < 0.62:
            shape.ink = True
            shape.color = None
            shape.family = None
            continue
        if object_index == 6 and shape.family in ("red", "brown", "pink"):
            shape.family = "orange"
            shape.color = FAMILY_COLORS["orange"]
        elif object_index == 7 and ry > 0.64:
            shape.family = "tan" if int(rx * 12.0) % 2 == 0 else "cream"
            shape.color = FAMILY_COLORS[shape.family]
        elif object_index == 5 and ry < 0.34:
            shape.family = "green"
            shape.color = FAMILY_COLORS["green"]
        elif object_index == 9 and ry < 0.52 and shape.family != "red":
            shape.family = "cream"
            shape.color = FAMILY_COLORS["cream"]
        elif object_index == 4 and ry > 0.72 and shape.family == "brown":
            shape.family = "orange"
            shape.color = FAMILY_COLORS["orange"]
        elif object_index == 8 and shape.family == "brown":
            shape.family = "orange"
            shape.color = FAMILY_COLORS["orange"]
        elif object_index == 3 and shape.family == "brown":
            shape.family = "tan"
            shape.color = FAMILY_COLORS["tan"]
    kept = [shape for shape in kept if shape.ink or shape.color is not None]

    # Holes for every contained child shape.
    holes_map: dict[int, list[list[tuple[float, float]]]] = {shape.index: [] for shape in kept}
    for parent in kept:
        for child in kept:
            if child is parent or child.area >= parent.area:
                continue
            if parent.polygon.contains(child.polygon.representative_point()):
                holes_map[parent.index].append(child.vector_points)
    kept.sort(key=lambda item: item.area, reverse=True)

    segments = []
    ink_shapes = []
    for shape in kept:
        points = [[round(x, 4), round(y, 4)] for x, y in shape.vector_points]
        holes = [[[round(x, 4), round(y, 4)] for x, y in hole] for hole in holes_map.get(shape.index, [])]
        if shape.ink:
            ink_shapes.append(points)
        else:
            segments.append({
                "id": "region_%d" % shape.index,
                "name": shape.family or "region",
                "target_color": shape.color,
                "polygon": points,
                "holes": holes,
            })
    if not segments:
        return None
    assign_high_contrast_palette(segments)
    level = {
        "id": TITLES[object_index].lower().replace(" ", "_"),
        "title": TITLES[object_index],
        "subtitle": SUBTITLES[object_index],
        "order": object_index + 1,
        "difficulty": 1 + object_index % 4,
        "bead_radius": BEAD_RADII[object_index],
        "tray_capacity": 60,
        "tray_columns": 15,
        "seed": SEEDS[object_index],
        "motif": "none",
        "par_moves": 45,
        "ink_color": INK_COLOR,
        "ink": ink_shapes,
        "segments": segments,
    }
    return level


def render_debug(level: dict, path: Path) -> None:
    canvas = np.full((900, 900, 3), (248, 238, 226), np.uint8)
    # Raw outline preview on a white stage; actual game normalises and smooths.
    all_points = [p for s in level["segments"] for p in s["polygon"]]
    xs = [p[0] for p in all_points]
    ys = [p[1] for p in all_points]
    min_x, max_x = min(xs), max(xs)
    min_y, max_y = min(ys), max(ys)
    span_x = max(1.0, max_x - min_x)
    span_y = max(1.0, max_y - min_y)
    scale = min((900 - 80) / span_x, (900 - 80) / span_y)
    ox = (900 - span_x * scale) * 0.5 - min_x * scale
    oy = (900 - span_y * scale) * 0.5 - min_y * scale

    def mapped(points):
        return np.array([[int(round(x * scale + ox)), int(round(y * scale + oy))] for x, y in points], np.int32)

    ordered = sorted(level["segments"], key=lambda s: -polygon_area(s["polygon"]))
    for segment in ordered:
        polygon = mapped(segment["polygon"])
        bgr = [int(segment["target_color"].lstrip("#")[i:i + 2], 16) for i in (4, 2, 0)]
        cv2.fillPoly(canvas, [polygon], bgr)
        for hole in segment["holes"]:
            cv2.fillPoly(canvas, [mapped(hole)], (248, 238, 226))
        line_color = tuple(int(v) for v in (np.array(bgr) * 0.45))
        cv2.polylines(canvas, [polygon], True, line_color, 2, cv2.LINE_AA)
    for ink in level["ink"]:
        cv2.fillPoly(canvas, [mapped(ink)], (32, 30, 38), cv2.LINE_AA)
    cv2.imwrite(str(path), canvas)


def polygon_area(points: list[list[float]]) -> float:
    area = 0.0
    for i, p in enumerate(points):
        q = points[(i + 1) % len(points)]
        area += p[0] * q[1] - q[0] * p[1]
    return abs(area) * 0.5


def main() -> None:
    if not SVG.exists() or not RASTER.exists():
        raise SystemExit("Vector contour or raster reference missing")
    image = cv2.imread(str(RASTER))
    groups = read_vector_objects()
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    DEBUG_DIR.mkdir(parents=True, exist_ok=True)
    tiles = []
    for object_index in range(10):
        row, column = object_index // 5, object_index % 5
        shapes = groups.get((row, column), [])
        level = build_level(object_index, shapes, image)
        if level is None:
            raise SystemExit(f"Could not build {TITLES[object_index]}")
        out_path = OUT_DIR / f"{TITLES[object_index].lower()}.json"
        out_path.write_text(json.dumps(level, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        preview_path = DEBUG_DIR / f"{TITLES[object_index].lower()}.png"
        render_debug(level, preview_path)
        tiles.append(preview_path)
        print(f"{TITLES[object_index]:10s} segments={len(level['segments']):2d} ink={len(level['ink']):2d}")
    tile = 360
    sheet = Image.new("RGB", (tile * 5, tile * 2 + 30), (235, 242, 250))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.truetype(str(ROOT / "assets" / "fonts" / "Nunito-SemiBold.ttf"), 22)
    for i, path in enumerate(tiles):
        img = Image.open(path)
        img.thumbnail((tile - 16, tile - 16))
        x = (i % 5) * tile + (tile - img.width) // 2
        y = (i // 5) * tile + (tile - img.height) // 2
        sheet.paste(img, (x, y))
        draw.text(((i % 5) * tile + 10, (i // 5) * tile + tile - 14), TITLES[i], fill=(30, 40, 60), font=font)
    sheet.save(DEBUG_DIR / "all_levels.png")


if __name__ == "__main__":
    main()
