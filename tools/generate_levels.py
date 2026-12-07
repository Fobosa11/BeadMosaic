#!/usr/bin/env python3
"""Generate the two bundled JSON sample levels.

This is a convenience script for the repository, not a runtime dependency.
It keeps the hand-tuned BР“В©zier silhouettes readable while shipping plain JSON
polygons that LevelLoader can consume on device.
"""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LEVELS = ROOT / "levels"


def cubic(a, c1, c2, b, steps=18):
    pts = []
    for i in range(1, steps + 1):
        t = i / steps
        omt = 1.0 - t
        x = a[0] * omt**3 + c1[0] * 3 * omt**2 * t + c2[0] * 3 * omt * t**2 + b[0] * t**3
        y = a[1] * omt**3 + c1[1] * 3 * omt**2 * t + c2[1] * 3 * omt * t**2 + b[1] * t**3
        pts.append((round(x, 2), round(y, 2)))
    return pts


def path(start, commands):
    points = [start]
    current = start
    for cmd in commands:
        if len(cmd) == 3:
            end, c1, c2 = cmd
            points.extend(cubic(current, c1, c2, end))
            current = end
        else:
            end = cmd[0]
            points.append(end)
            current = end
    return points


def mirror(points, axis=450.0):
    return [(round(axis * 2 - x, 2), y) for x, y in points]


def area(poly):
    return abs(sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))) * 0.5


# ---------------------------------------------------------------------------
# Flutter: four asymmetric butterfly wings.
# ---------------------------------------------------------------------------

upper_left = path(
    (438, 450),
    [
        ((300, 320), (395, 395), (350, 344)),
        ((150, 220), (260, 295), (210, 255)),
        ((92, 215), (125, 220), (104, 198)),
        ((68, 290), (62, 225), (55, 262)),
        ((150, 380), (92, 332), (112, 360)),
        ((292, 452), (198, 414), (250, 438)),
        ((430, 500), (350, 470), (400, 490)),
        ((440, 452), (440, 490), (440, 470)),
    ],
)

lower_left = path(
    (438, 522),
    [
        ((330, 558), (402, 548), (362, 552)),
        ((228, 638), (300, 572), (262, 608)),
        ((164, 742), (194, 672), (170, 708)),
        ((158, 820), (154, 770), (148, 800)),
        ((218, 852), (178, 852), (198, 862)),
        ((310, 792), (252, 838), (284, 816)),
        ((398, 692), (344, 762), (380, 722)),
        ((440, 590), (420, 650), (434, 620)),
        ((440, 522), (440, 560), (440, 535)),
    ],
)

flutter = {
    "id": "flutter",
    "title": "Flutter",
    "subtitle": "Four wings, four colours. Let every crystal find its home.",
    "order": 1,
    "difficulty": 1,
    "bead_radius": 10.0,
    "tray_capacity": 60,
    "tray_columns": 15,
    "seed": 817263,
    "motif": "butterfly",
    "par_moves": 30,
    "segments": [
        {"id": "wing_ul", "name": "Coral wing", "target_color": "#FF6B7D", "polygon": upper_left},
        {"id": "wing_ur", "name": "Sky wing", "target_color": "#4DB8FF", "polygon": mirror(upper_left)},
        {"id": "wing_ll", "name": "Sun wing", "target_color": "#FFC857", "polygon": lower_left},
        {"id": "wing_lr", "name": "Violet wing", "target_color": "#9A7BFF", "polygon": mirror(lower_left)},
    ],
}

# ---------------------------------------------------------------------------
# Up & Away: four balloon gores sharing a curved top apex.
# ---------------------------------------------------------------------------

outer_left = path(
    (450, 112),
    [
        ((334, 135), (410, 118), (374, 124)),
        ((222, 198), (286, 144), (248, 166)),
        ((154, 302), (177, 228), (158, 260)),
        ((138, 422), (140, 348), (133, 390)),
        ((166, 546), (142, 462), (150, 510)),
        ((232, 632), (186, 585), (208, 614)),
        ((300, 664), (254, 650), (276, 665)),
    ],
)
inner_left = path(
    (450, 112),
    [
        ((402, 190), (438, 140), (418, 162)),
        ((330, 342), (380, 240), (350, 288)),
        ((306, 500), (314, 396), (300, 448)),
        ((330, 620), (310, 542), (320, 580)),
        ((360, 686), (340, 650), (352, 670)),
    ],
)
centre_seam = path(
    (450, 112),
    [
        ((450, 260), (450, 166), (450, 212)),
        ((450, 430), (450, 336), (450, 382)),
        ((450, 700), (450, 532), (450, 616)),
    ],
)
outer_right = mirror(outer_left)
inner_right = mirror(inner_left)


def reversed_pts(pts):
    return list(reversed(pts))


balloon_segments = [
    {
        "id": "gore_left_outer",
        "name": "Coral gore",
        "target_color": "#FF7A72",
        # Outer silhouette down, across the balloon mouth, then up the seam.
        "polygon": outer_left + [(318, 680), (340, 685), (360, 686)] + reversed_pts(inner_left)[1:],
    },
    {
        "id": "gore_left_inner",
        "name": "Sun gore",
        "target_color": "#FFC857",
        "polygon": inner_left + [(390, 696), (420, 699), (450, 700)] + reversed_pts(centre_seam)[1:],
    },
    {
        "id": "gore_right_inner",
        "name": "Mint gore",
        "target_color": "#35D6B2",
        "polygon": centre_seam + [(450, 700), (480, 699), (510, 696), (540, 686)] + reversed_pts(inner_right)[1:],
    },
    {
        "id": "gore_right_outer",
        "name": "Sky gore",
        "target_color": "#4DB8FF",
        "polygon": inner_right + [(560, 685), (582, 680), (600, 664)] + reversed_pts(outer_right)[1:],
    },
]

balloon = {
    "id": "up_and_away",
    "title": "Up & Away",
    "subtitle": "A pocket-sized balloon with a four-colour envelope.",
    "order": 2,
    "difficulty": 2,
    "bead_radius": 10.0,
    "tray_capacity": 60,
    "tray_columns": 15,
    "seed": 394821,
    "motif": "balloon",
    "par_moves": 36,
    "segments": balloon_segments,
}

LEVELS.mkdir(parents=True, exist_ok=True)
for name, data in (("level_01.json", flutter), ("level_02.json", balloon)):
    (LEVELS / name).write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(name, "segments", len(data["segments"]), "areas", [round(area(s["polygon"])) for s in data["segments"]])


