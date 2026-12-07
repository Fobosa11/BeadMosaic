#!/usr/bin/env python3
"""Rebuild the ten bundled levels from the owner's bead-art reference sheet.

The source is a raster, so this tool performs a controlled vectorisation:

* find the ten objects on the flat blue background;
* split each object into semantic colour families (red / cyan / cream / tan ...);
* close bead-scale gaps, reject thin background halos and noise components;
* keep holes that belong to a smaller child colour region;
* extract the remaining dark line/details for a faithful ink overlay;
* normalise all contours into LevelLoader's coordinate space and report cell counts.

No shapes are invented: every polygon comes from the supplied artwork.
"""

from __future__ import annotations

import json
import math
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from shapely.geometry import LinearRing, MultiPolygon, Polygon
from level_palette import assign_high_contrast_palette

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "docs" / "reference" / "bead_patterns.jpg"
LEVELS = ROOT / "levels"
DEBUG = ROOT / "docs" / "reference" / "generated_levels"
DESIGN_SIZE = 900.0
ART_MARGIN = 40.0
DEFAULT_BEAD_RADIUS = 15.0

# Palette sampled/curated from the supplied reference sheet.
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

# Priority is also the overlap resolution order: earlier families win.
ALL_FAMILIES = list(FAMILY_COLORS.keys())


@dataclass
class ObjectSpec:
    slug: str
    title: str
    subtitle: str
    families: list[str]
    bead_radius: float = DEFAULT_BEAD_RADIUS
    min_area: int = 420
    cream_min_extent: float = 0.5
    ink: bool = True
    ink_min_area: float = 70.0
    drop_pink_below: float = 1.1
    par_moves: int = 42
    seed: int = 1
    motif: str = "none"


OBJECTS = [
    ObjectSpec(
        "butterfly", "Butterfly", "Four jewelled wings and a tiny dark body.",
        ["red", "orange", "yellow", "green", "cyan", "blue", "purple", "pink", "cream"],
        bead_radius=11.1, min_area=300, par_moves=42, seed=11001,
    ),
    ObjectSpec(
        "watermelon", "Watermelon", "A cool slice with a bright green rind.",
        ["red", "green", "cream", "yellow", "pink", "blue", "orange"],
        bead_radius=12.3, min_area=500, par_moves=34, seed=23002,
    ),
    ObjectSpec(
        "cat", "Cat", "A warm little face with pink ears and whiskers.",
        ["tan", "orange", "pink", "cream", "brown", "purple", "cyan", "yellow"], bead_radius=16.0, min_area=650, ink_min_area=900.0, drop_pink_below=0.65, par_moves=38, seed=34003,
    ),
    ObjectSpec(
        "balloon", "Balloon", "A striped balloon, basket and a pocket of sky.",
        ["red", "orange", "yellow", "green", "cyan", "blue", "cream", "pink"],
        bead_radius=11.6, min_area=360, par_moves=42, seed=45004,
    ),
    ObjectSpec(
        "rocket", "Rocket", "A toy rocket with a warm flame and a blue porthole.",
        ["red", "cream", "orange", "yellow", "cyan", "sky", "blue", "periwinkle"],
        bead_radius=10.0, min_area=400, par_moves=38, seed=56005,
    ),
    ObjectSpec(
        "strawberry", "Strawberry", "A bright berry with a crown of green leaves.",
        ["red", "green", "yellow", "cream", "orange", "pink", "brown"], bead_radius=12.3, min_area=360, par_moves=36, seed=67006,
    ),
    ObjectSpec(
        "sun", "Sun", "A warm smiling sun with orange rays.",
        ["yellow", "orange", "red", "pink", "cream", "blue", "purple"], bead_radius=12.5, min_area=380, par_moves=36, seed=78007,
    ),
    ObjectSpec(
        "cupcake", "Cupcake", "Pink frosting, a golden wrapper and sugar sprinkles.",
        ["pink", "magenta", "cream", "tan", "orange", "yellow", "green", "blue"],
        bead_radius=12.4, min_area=260, par_moves=46, seed=89008,
    ),
    ObjectSpec(
        "fish", "Fish", "A tropical fish in blue, yellow and tangerine.",
        ["blue", "periwinkle", "cyan", "teal", "yellow", "orange", "cream"], bead_radius=12.1, min_area=320, par_moves=40, seed=90009,
    ),
    ObjectSpec(
        "mushroom", "Mushroom", "A red toadstool with cream spots and a little door.",
        ["red", "cream", "tan", "brown", "green", "blue", "yellow"],
        bead_radius=13.6, min_area=420, cream_min_extent=0.5, par_moves=36, seed=100010,
    ),
]


def hsv_families(hsv: np.ndarray) -> dict[str, np.ndarray]:
    H = hsv[:, :, 0].astype(np.int32)
    S = hsv[:, :, 1].astype(np.int32)
    V = hsv[:, :, 2].astype(np.int32)
    return {
        "red": (((H <= 9) | (H >= 171)) & (S >= 105) & (V >= 50)),
        "orange": ((H >= 10) & (H <= 22) & (S >= 140) & (V >= 150)),
        "yellow": ((H >= 23) & (H <= 39) & (S >= 90) & (V >= 120)),
        "green": ((H >= 40) & (H <= 74) & (S >= 80) & (V >= 45)),
        "teal": ((H >= 75) & (H <= 90) & (S >= 80) & (V >= 45)),
        "cyan": ((H >= 86) & (H <= 104) & (S >= 70) & (V >= 90)),
        "sky": ((H >= 92) & (H <= 112) & (S >= 25) & (S <= 110) & (V >= 150)),
        "blue": ((H >= 105) & (H <= 126) & (S >= 110) & (V >= 55)),
        "periwinkle": ((H >= 115) & (H <= 140) & (S >= 35) & (S <= 105) & (V >= 150)),
        "purple": ((H >= 130) & (H <= 155) & (S >= 80) & (V >= 50)),
        "magenta": ((H >= 148) & (H <= 170) & (S >= 80) & (V >= 60)),
        "pink": (((H >= 160) | (H <= 4)) & (S >= 35) & (S <= 145) & (V >= 140)),
        "rose": (((H >= 160) | (H <= 4)) & (S >= 15) & (S <= 60) & (V >= 170)),
        "cream": ((S < 38) & (V > 185)),
        "tan": ((H >= 8) & (H <= 35) & (S >= 38) & (S < 135) & (V > 110)),
        "brown": ((H >= 5) & (H <= 40) & (S >= 135) & (V > 35)),
    }


def read_objects(image: np.ndarray) -> list[tuple[str, int, int, int, int, int]]:
    bg = image[10, 10].astype(np.float32)
    dist = np.linalg.norm(image.astype(np.float32) - bg, axis=2)
    raw = (dist > 25).astype(np.uint8)
    closed = cv2.morphologyEx(raw, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(closed, 8)
    found: list[tuple[str, int, int, int, int, int]] = []
    components: list[tuple[int, int, int, int, int]] = []
    for i in range(1, count):
        area = int(stats[i, cv2.CC_STAT_AREA])
        if area > 10000:
            x, y, w, h, _ = stats[i]
            components.append((int(x), int(y), int(w), int(h), i))
    components.sort(key=lambda value: (value[1] // 500, value[0]))
    for idx, component in enumerate(components[:10]):
        spec = OBJECTS[idx]
        x, y, w, h, label = component
        found.append((spec.slug, x, y, w, h, label))
    return found


def component_polygons(mask: np.ndarray, min_area: float, min_extent: float) -> list[tuple[np.ndarray, list[np.ndarray]]]:
    contours, hierarchy = cv2.findContours(mask, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_SIMPLE)
    if hierarchy is None:
        return []
    hierarchy = hierarchy[0]
    result: list[tuple[np.ndarray, list[np.ndarray]]] = []
    for i, contour in enumerate(contours):
        if hierarchy[i][3] != -1:
            continue
        area = cv2.contourArea(contour)
        if area < min_area:
            continue
        x, y, w, h = cv2.boundingRect(contour)
        if w <= 0 or h <= 0:
            continue
        extent = area / float(w * h)
        if area < 4500.0 and extent < min_extent:
            continue
        holes: list[np.ndarray] = []
        child = hierarchy[i][2]
        while child != -1:
            child_area = cv2.contourArea(contours[child])
            if child_area >= 420.0:
                holes.append(contours[child])
            child = hierarchy[child][0]
        result.append((contour, holes))
    return result


def simplify(contour: np.ndarray, epsilon: float = 1.8) -> list[list[float]]:
    approx = cv2.approxPolyDP(contour, epsilon, True)
    points: list[list[float]] = []
    for point in approx:
        item = [round(float(point[0][0]), 2), round(float(point[0][1]), 2)]
        if not points or (abs(points[-1][0] - item[0]) + abs(points[-1][1] - item[1])) > 0.05:
            points.append(item)
    if len(points) < 3:
        return []
    polygon = Polygon(points)
    ring = LinearRing(points)
    if not polygon.is_valid or not ring.is_simple or polygon.area < 1.0:
        repaired = polygon.buffer(0)
        if isinstance(repaired, MultiPolygon):
            repaired = max(repaired.geoms, key=lambda item: item.area)
        if repaired.geom_type != "Polygon" or repaired.area < 1.0:
            return []
        points = [[round(float(x), 2), round(float(y), 2)] for x, y in list(repaired.exterior.coords)[:-1]]
    if len(points) < 3 or not LinearRing(points).is_simple:
        return []
    return points


def normalize_segments(segments: list[dict]) -> tuple[list[dict], dict]:
    # Keep the same normalisation used by LevelLoader.gd.
    all_points = [point for segment in segments for point in segment["polygon"]]
    xs = [p[0] for p in all_points]
    ys = [p[1] for p in all_points]
    min_x, max_x = min(xs), max(xs)
    min_y, max_y = min(ys), max(ys)
    width = max(1.0, max_x - min_x)
    height = max(1.0, max_y - min_y)
    span = DESIGN_SIZE - ART_MARGIN * 2.0
    scale = min(span / width, span / height)
    fitted = np.array([width * scale, height * scale])
    offset = np.array([(DESIGN_SIZE - fitted[0]) * 0.5 - min_x * scale, (DESIGN_SIZE - fitted[1]) * 0.5 - min_y * scale])

    def transform(points: list[list[float]]) -> list[list[float]]:
        return [[round(p[0] * scale + offset[0], 2), round(p[1] * scale + offset[1], 2)] for p in points]

    transformed: list[dict] = []
    for segment in segments:
        transformed.append({
            **segment,
            "polygon": transform(segment["polygon"]),
            "holes": [transform(hole) for hole in segment["holes"]],
        })
    return transformed, {"scale": scale, "offset": offset}


def count_cells(segments: list[dict], bead_radius: float) -> int:
    col_step = 2.0 * bead_radius
    row_step = math.sqrt(3.0) * bead_radius
    margin = bead_radius * 0.55
    total = 0
    for segment in segments:
        polygon = np.array(segment["polygon"], dtype=np.float32)
        holes = [np.array(hole, dtype=np.float32) for hole in segment["holes"]]
        bounds = cv2.boundingRect(polygon)
        cells = 0
        row_min = int((bounds[1] - row_step) / row_step) - 1
        row_max = int((bounds[1] + bounds[3] + row_step) / row_step) + 2
        for row in range(row_min, row_max):
            shift = 0.5 if row % 2 else 0.0
            col_min = int((bounds[0] - col_step) / col_step - shift) - 1
            col_max = int((bounds[0] + bounds[2] + col_step) / col_step - shift) + 2
            for col in range(col_min, col_max):
                center = (float((col + shift) * col_step), float(row * row_step))
                if cv2.pointPolygonTest(polygon, center, False) < 0:
                    continue
                if cv2.pointPolygonTest(polygon, center, True) < margin:
                    continue
                in_hole = False
                for hole in holes:
                    if cv2.pointPolygonTest(hole, center, False) >= 0:
                        in_hole = True
                        break
                    if cv2.pointPolygonTest(hole, center, True) > -margin:
                        in_hole = True
                        break
                if in_hole:
                    continue
                cells += 1
        segment["cells_est"] = cells
        total += cells
    return total


def holes_are_children(segments: list[dict]) -> None:
    """Keep holes only when another filled region occupies that area."""
    for segment in segments:
        valid_holes = []
        for hole in segment.get("holes", []):
            if len(hole) < 3:
                continue
            hole_poly = np.array(hole, dtype=np.float32)
            center = tuple(np.mean(hole_poly, axis=0))
            occupied = False
            for other in segments:
                if other is segment:
                    continue
                if cv2.pointPolygonTest(np.array(other["polygon"], dtype=np.float32), center, False) >= 0:
                    occupied = True
                    break
            if occupied:
                valid_holes.append(hole)
        segment["holes"] = valid_holes


def extract_dark_details(crop: np.ndarray, object_mask: np.ndarray, scale: float, offset: np.ndarray, spec: ObjectSpec) -> list[list[list[float]]]:
    hsv = cv2.cvtColor(crop, cv2.COLOR_BGR2HSV)
    dark = (((hsv[:, :, 2] < 55) & (object_mask > 0)) * 255).astype(np.uint8)
    dark = cv2.morphologyEx(dark, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)))
    contours, _ = cv2.findContours(dark, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    result: list[list[list[float]]] = []
    object_bounds = cv2.boundingRect(object_mask)
    ox, oy, ow, oh = object_bounds
    for contour in contours:
        area = cv2.contourArea(contour)
        if area < spec.ink_min_area or area > 10000.0:
            continue
        x, y, w, h = cv2.boundingRect(contour)
        if w <= 0 or h <= 0:
            continue
        extent = area / float(w * h)
        # Long, thin loops are duplicate silhouettes/ear rims. They belong to the
        # segment outline pass, not to the ink-detail layer.
        if area > 700.0 and extent < 0.18:
            continue
        # The heavy silhouette is deliberately left to the segment outlines.
        if x <= ox + 8 or y <= oy + 8 or x + w >= ox + ow - 8 or y + h >= oy + oh - 8:
            continue
        points = simplify(contour, 1.0)
        if len(points) < 3:
            continue
        transformed = []
        for point in points:
            transformed.append([
                round(float(point[0]) * scale + offset[0], 2),
                round(float(point[1]) * scale + offset[1], 2),
            ])
        result.append(transformed)
    return result


def build_level(spec: ObjectSpec, image: np.ndarray, found: tuple[str, int, int, int, int, int]) -> dict | None:
    _, x, y, w, h, component_label = found
    pad = 24
    x0, y0 = max(0, x - pad), max(0, y - pad)
    x1, y1 = min(image.shape[1], x + w + pad), min(image.shape[0], y + h + pad)
    crop = image[y0:y1, x0:x1].copy()
    label_crop = None
    # Recreate object mask for this component in the crop.
    bg = image[10, 10].astype(np.float32)
    dist = np.linalg.norm(image.astype(np.float32) - bg, axis=2)
    raw = (dist > 25).astype(np.uint8)
    closed = cv2.morphologyEx(raw, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
    _, labels, _, _ = cv2.connectedComponentsWithStats(closed, 8)
    object_mask = (labels[y0:y1, x0:x1] == component_label).astype(np.uint8)
    object_bounds = cv2.boundingRect(object_mask)
    eroded = cv2.erode(object_mask, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 13)))
    edge_band = cv2.subtract(object_mask, cv2.erode(object_mask, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (25, 25))))

    smoothed = cv2.medianBlur(crop, 5)
    hsv = cv2.cvtColor(smoothed, cv2.COLOR_BGR2HSV)
    family_masks = hsv_families(hsv)
    valid = eroded > 0
    assigned = np.full(crop.shape[:2], -1, dtype=np.int32)
    for index, family in enumerate(spec.families):
        mask = family_masks[family] & valid & (assigned < 0)
        assigned[mask] = index

    # Fallback: inside the eroded silhouette every non-ink pixel belongs to the
    # nearest allowed family. This closes the large gaps that pure HSV windows
    # leave on shaded bead work, without introducing colours the object does not
    # use.
    unassigned = valid & (assigned < 0) & (hsv[:, :, 2] >= 70)
    if np.any(unassigned):
        lab_image = cv2.cvtColor(smoothed, cv2.COLOR_BGR2LAB).astype(np.float32)
        family_lab = []
        for family in spec.families:
            color = np.array([int(FAMILY_COLORS[family].lstrip("#")[i:i + 2], 16) for i in (4, 2, 0)], np.uint8)
            family_lab.append(cv2.cvtColor(color.reshape(1, 1, 3), cv2.COLOR_BGR2LAB).reshape(3).astype(np.float32))
        family_lab = np.array(family_lab)
        flat_lab = lab_image.reshape(-1, 3)
        distances = ((flat_lab[:, None, :] - family_lab[None, :, :]) ** 2).sum(axis=2)
        nearest = distances.argmin(axis=1).reshape(crop.shape[:2])
        assigned[unassigned] = nearest[unassigned]

    kernel_close = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))
    kernel_open = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    raw_segments: list[dict] = []
    for index, family in enumerate(spec.families):
        mask = ((assigned == index) * 255).astype(np.uint8)
        if int(np.count_nonzero(mask)) < 120:
            continue
        mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, kernel_close)
        mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, kernel_open)
        min_extent = spec.cream_min_extent if family == "cream" else 0.12
        for contour, holes in component_polygons(mask, float(spec.min_area), min_extent):
            xb, yb, wb, hb = cv2.boundingRect(contour)
            area = cv2.contourArea(contour)
            # Drop thin glints/halos that hug the object silhouette.
            if area < 4000.0 and wb > 0 and hb > 0:
                overlap_band = np.count_nonzero(edge_band[yb:yb + hb, xb:xb + wb])
                bbox_area = max(1, wb * hb)
                if overlap_band / float(bbox_area) > 0.35 and area < 2800.0:
                    continue
            polygon = simplify(contour, 2.0)
            if len(polygon) < 3:
                continue
            if family == "pink" and spec.drop_pink_below < 1.0:
                _, cy, _, ch = cv2.boundingRect(contour)
                relative_y = (cy + ch * 0.5 - object_bounds[1]) / max(1.0, object_bounds[3])
                if relative_y > spec.drop_pink_below:
                    continue
            clean_holes = []
            for hole in holes:
                cleaned = simplify(hole, 1.6)
                if len(cleaned) >= 3:
                    clean_holes.append(cleaned)
            raw_segments.append({
                "family": family,
                "target_color": FAMILY_COLORS[family],
                "polygon": polygon,
                "holes": clean_holes,
                "_area": area,
            })

    if not raw_segments:
        return None

    raw_segments.sort(key=lambda s: s["_area"], reverse=True)
    # Transform once, retain only segments that can host at least one cell.
    normalized, metrics = normalize_segments(raw_segments)
    count_cells(normalized, spec.bead_radius)
    normalized = [s for s in normalized if s.get("cells_est", 0) > 0]
    holes_are_children(normalized)
    # Recalculate now that non-child holes have been filled.
    count_cells(normalized, spec.bead_radius)
    normalized = [s for s in normalized if s.get("cells_est", 0) > 0]
    holes_are_children(normalized)
    normalized.sort(key=lambda s: s["_area"], reverse=True)

    scale = metrics["scale"]
    offset = metrics["offset"]
    ink = extract_dark_details(crop, object_mask, scale, offset, spec) if spec.ink else []
    level = {
        "id": spec.slug,
        "title": spec.title,
        "subtitle": spec.subtitle,
        "order": OBJECTS.index(spec) + 1,
        "difficulty": 1 + (OBJECTS.index(spec) % 4),
        "bead_radius": spec.bead_radius,
        "tray_capacity": 60,
        "tray_columns": 15,
        "seed": spec.seed,
        "motif": spec.motif,
        "par_moves": spec.par_moves,
        "ink_color": INK_COLOR,
        "ink": ink,
        "segments": [],
    }
    for segment in normalized:
        level["segments"].append({
            "id": f"{spec.slug}_{len(level['segments'])}",
            "name": segment["family"],
            "target_color": segment["target_color"],
            "polygon": segment["polygon"],
            "holes": segment["holes"],
        })
    assign_high_contrast_palette(level["segments"])
    return level


def render_debug(level: dict, path: Path) -> None:
    canvas = np.full((900, 900, 3), (248, 238, 226), np.uint8)
    for segment in sorted(level["segments"], key=lambda s: -polygon_area(s["polygon"])):
        polygon = np.array(segment["polygon"], dtype=np.int32)
        color = hex_to_bgr(segment["target_color"])
        cv2.drawContours(canvas, [polygon], -1, color, -1)
        for hole in segment["holes"]:
            hole_poly = np.array(hole, dtype=np.int32)
            cv2.drawContours(canvas, [hole_poly], -1, (248, 238, 226), -1)
        cv2.drawContours(canvas, [polygon], -1, (28, 28, 34), 3)
    for ink in level.get("ink", []):
        poly = np.array(ink, dtype=np.int32)
        cv2.drawContours(canvas, [poly], -1, (32, 30, 38), -1)
    cv2.imwrite(str(path), canvas)


def polygon_area(points: list[list[float]]) -> float:
    area = 0.0
    for i, point in enumerate(points):
        nxt = points[(i + 1) % len(points)]
        area += point[0] * nxt[1] - nxt[0] * point[1]
    return abs(area) * 0.5


def hex_to_bgr(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return int(value[4:6], 16), int(value[2:4], 16), int(value[0:2], 16)


def main() -> None:
    image = cv2.imread(str(SOURCE))
    if image is None:
        raise SystemExit(f"Missing reference image: {SOURCE}")
    LEVELS.mkdir(parents=True, exist_ok=True)
    DEBUG.mkdir(parents=True, exist_ok=True)
    found = read_objects(image)
    if len(found) != 10:
        raise SystemExit(f"Expected 10 objects, found {len(found)}")

    # Remove the old placeholder levels.
    for old in LEVELS.glob("level_*.json"):
        old.unlink()
    for old in LEVELS.glob("gem.svg"):
        old.unlink()
    for old in LEVELS.glob("gem.svg.import"):
        old.unlink()

    tiles = []
    total_cells = 0
    for spec, item in zip(OBJECTS, found):
        level = build_level(spec, image, item)
        if level is None:
            raise SystemExit(f"Could not build {spec.slug}")
        count_cells(level["segments"], spec.bead_radius)
        cells_list = [int(segment.get("cells_est", 0)) for segment in level["segments"]]
        cells = sum(cells_list)
        total_cells += cells
        for segment in level["segments"]:
            segment.pop("cells_est", None)
        out_path = LEVELS / f"{spec.slug}.json"
        out_path.write_text(json.dumps(level, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        debug_render = DEBUG / f"{spec.slug}.png"
        render_debug(level, debug_render)
        print(f"{spec.slug:10s} segments={len(level['segments']):2d} cells={cells:4d} min={min(cells_list) if cells_list else 0:3d} ink={len(level['ink'])}")
        tiles.append(debug_render)

    # Contact sheet of the generated silhouettes.
    tile = 390
    sheet = Image.new("RGB", (tile * 5, tile * 2 + 40), (235, 242, 250))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.truetype(str(ROOT / "assets" / "fonts" / "Nunito-SemiBold.ttf"), 22)
    for index, path in enumerate(tiles):
        image_tile = Image.open(path).convert("RGB")
        image_tile.thumbnail((tile - 20, tile - 20))
        x = (index % 5) * tile + (tile - image_tile.width) // 2
        y = (index // 5) * tile + (tile - image_tile.height) // 2
        sheet.paste(image_tile, (x, y))
        draw.text(((index % 5) * tile + 12, (index // 5) * tile + tile - 12), OBJECTS[index].title, fill=(30, 40, 60), font=font)
    sheet.save(DEBUG / "all_levels.png")
    print(f"total cells: {total_cells}")


if __name__ == "__main__":
    main()
