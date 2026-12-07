"""Shared high-contrast palette assignment for generated level segments."""

from __future__ import annotations

from collections import defaultdict

PALETTE = (
    "#F94144",  # red
    "#F3722C",  # orange
    "#F9C74F",  # gold
    "#43AA8B",  # green
    "#00B4D8",  # cyan
    "#4361EE",  # blue
    "#8338EC",  # violet
    "#F72585",  # pink
    "#FFF3B0",  # cream
    "#6F4518",  # brown
)
MIN_COLORS = 8
MAX_COLORS = 9


def _rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return tuple(int(value[index:index + 2], 16) for index in (0, 2, 4))


def _area(points: list[list[float]]) -> float:
    return abs(sum(
        points[index][0] * points[(index + 1) % len(points)][1]
        - points[(index + 1) % len(points)][0] * points[index][1]
        for index in range(len(points))
    )) * 0.5


def _distance(left: str, right: str) -> int:
    return sum((a - b) ** 2 for a, b in zip(_rgb(left), _rgb(right)))


def assign_high_contrast_palette(segments: list[dict]) -> None:
    """Keep up to nine dominant source colors and add vivid colors to details."""
    areas_by_color: dict[str, float] = defaultdict(float)
    for segment in segments:
        color = str(segment["target_color"]).upper()
        segment["target_color"] = color
        areas_by_color[color] += _area(segment["polygon"])

    dominant_colors = sorted(
        areas_by_color,
        key=lambda color: areas_by_color[color],
        reverse=True,
    )[:MAX_COLORS]
    color_map: dict[str, str] = {}
    used_palette: list[str] = []
    for source_color in dominant_colors:
        available = [color for color in PALETTE if color not in used_palette]
        mapped = min(available, key=lambda color: _distance(source_color, color))
        color_map[source_color] = mapped
        used_palette.append(mapped)

    for source_color in areas_by_color:
        if source_color not in color_map:
            color_map[source_color] = min(
                used_palette,
                key=lambda color: _distance(source_color, color),
            )
    for segment in segments:
        segment["target_color"] = color_map[str(segment["target_color"]).upper()]

    required_colors = min(MIN_COLORS, len(segments))
    assigned_colors = {str(segment["target_color"]) for segment in segments}
    segment_counts: dict[str, int] = defaultdict(int)
    for segment in segments:
        segment_counts[str(segment["target_color"])] += 1
    small_segments = sorted(segments, key=lambda segment: _area(segment["polygon"]))
    recolored_segments: set[int] = set()
    while len(assigned_colors) < required_colors:
        available = [color for color in PALETTE if color not in assigned_colors]
        next_color = max(
            available,
            key=lambda color: min(_distance(color, used) for used in assigned_colors),
        )
        for segment in small_segments:
            source_color = str(segment["target_color"])
            if id(segment) not in recolored_segments and segment_counts[source_color] > 1:
                segment_counts[source_color] -= 1
                segment["target_color"] = next_color
                segment_counts[next_color] += 1
                assigned_colors.add(next_color)
                recolored_segments.add(id(segment))
                break
