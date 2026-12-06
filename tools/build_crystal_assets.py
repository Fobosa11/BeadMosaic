#!/usr/bin/env python3
"""Turn the supplied ruby cut-out into a reusable crystal sprite family.

The source has a flat black background. We key it out, preserve the facet
lighting as a grayscale height/value map, then tint that map into the game's
main bead colours. CrystalLibrary uses crystal_base.png for arbitrary custom
SVG colours, while the pre-tinted files are ready-made assets for artists.
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets" / "crystals" / "crystal_source.jpg"
OUT = ROOT / "assets" / "crystals"
OUT.mkdir(parents=True, exist_ok=True)

COLORS = {
    "coral": "#FF6F7D",
    "amber": "#FFC857",
    "mint": "#3DD6B5",
    "sky": "#4DB8FF",
    "violet": "#9A7BFF",
    "pink": "#FF8FC7",
    "teal": "#2EBFC4",
    "orange": "#FFA45C",
    "blue": "#5B8CFF",
    "cream": "#FFF3D6",
}


def hex_color(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


def smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def main() -> None:
    source = Image.open(SOURCE).convert("RGB")
    arr = np.asarray(source).astype(np.float32) / 255.0
    max_channel = arr.max(axis=2)

    # Pure black is background. Very dark gem facets stay opaque because their
    # red channel is still well above the JPEG floor.
    alpha = smoothstep(0.028, 0.10, max_channel)
    # Remove faint JPEG haze from the outer corners; the cut gem occupies a
    # clean central region.
    alpha[max_channel < 0.045] = 0.0

    value = max_channel.copy()
    opaque = alpha > 0.25
    if opaque.sum() > 0:
        ceiling = np.percentile(value[opaque], 98.5)
        value = np.clip(value / max(ceiling, 1e-5), 0.0, 1.0)
    value = np.power(value, 0.88)

    # Crop to the crystal, with a tiny transparent breathing room.
    ys, xs = np.where(alpha > 0.08)
    if len(xs) == 0:
        raise RuntimeError("Could not find the crystal silhouette")
    x0, x1 = max(0, xs.min() - 4), min(source.width, xs.max() + 5)
    y0, y1 = max(0, ys.min() - 4), min(source.height, ys.max() + 5)
    alpha = alpha[y0:y1, x0:x1]
    value = value[y0:y1, x0:x1]

    # Square it so the sprite can be drawn at any size without distortion.
    h, w = alpha.shape
    side = max(h, w)
    pad_y = (side - h) // 2
    pad_x = (side - w) // 2
    alpha_sq = np.zeros((side, side), dtype=np.float32)
    value_sq = np.zeros((side, side), dtype=np.float32)
    alpha_sq[pad_y : pad_y + h, pad_x : pad_x + w] = alpha
    value_sq[pad_y : pad_y + h, pad_x : pad_x + w] = value

    # A subtle glassy rim helps each sprite read against pale bead wells.
    from scipy.ndimage import binary_erosion

    inner = binary_erosion(alpha_sq > 0.4, iterations=3)
    rim = np.clip(alpha_sq - inner.astype(np.float32), 0.0, 1.0)
    base = np.clip(value_sq * 0.92 + rim * 0.35, 0.0, 1.0)
    rgba = np.zeros((side, side, 4), dtype=np.uint8)
    rgba[..., 0] = np.clip(base * 255.0, 0, 255).astype(np.uint8)
    rgba[..., 1] = rgba[..., 0]
    rgba[..., 2] = rgba[..., 0]
    rgba[..., 3] = np.clip(alpha_sq * 255.0, 0, 255).astype(np.uint8)
    base_image = Image.fromarray(rgba, "RGBA")
    # 192 px is plenty at 1080p and still crisp on high-dpi phones.
    target = 192
    base_image = base_image.resize((target, target), Image.Resampling.LANCZOS)
    base_image.save(OUT / "crystal_base.png", optimize=True)

    def tint(rgb: tuple[int, int, int]) -> Image.Image:
        b = np.asarray(base_image).astype(np.float32) / 255.0
        v = b[..., 0]
        a = b[..., 3]
        target_rgb = np.array(rgb, dtype=np.float32) / 255.0
        # Facet value -> tinted glass. Bright facets lean toward white.
        shade = 0.38 + 0.88 * v
        col = target_rgb[None, None, :] * shade[:, :, None]
        highlight = np.power(v, 5.0)[:, :, None] * 0.72
        col = col * (1.0 - highlight) + np.ones_like(col) * highlight
        # Dark border facets stay saturated but not pitch black.
        col = np.clip(col, 0.0, 1.0)
        out = np.zeros((target, target, 4), dtype=np.uint8)
        out[..., :3] = (col * 255.0).astype(np.uint8)
        out[..., 3] = np.clip(a * 255.0, 0, 255).astype(np.uint8)
        return Image.fromarray(out, "RGBA")

    generated: list[tuple[str, Image.Image]] = []
    for name, hexcode in COLORS.items():
        image = tint(hex_color(hexcode))
        image.save(OUT / f"{name}.png", optimize=True)
        generated.append((name, image))

    # Contact sheet for the README / designers.
    tile = 184
    label_h = 40
    columns = 5
    rows = (len(generated) + columns - 1) // columns
    sheet = Image.new("RGB", (columns * tile + 32, rows * (tile + label_h) + 32), (234, 243, 255))
    draw = ImageDraw.Draw(sheet)
    for i, (name, image) in enumerate(generated):
        col = i % columns
        row = i // columns
        x = 16 + col * tile
        y = 16 + row * (tile + label_h)
        checker = Image.new("RGBA", (160, 160), (255, 255, 255, 255))
        gem = image.resize((160, 160), Image.Resampling.LANCZOS)
        checker.alpha_composite(gem, (0, 0))
        sheet.paste(checker.convert("RGB"), (x + 12, y))
        try:
            font = ImageFont.truetype(str(ROOT / "assets" / "fonts" / "Nunito-SemiBold.ttf"), 22)
        except Exception:
            font = ImageFont.load_default()
        draw.text((x + 12, y + 168), name.capitalize(), fill=(38, 50, 75), font=font)
    sheet.save(ROOT / "docs" / "crystal_palette.png", optimize=True)
    print("crystal base", base_image.size, "variants", len(generated))
    print("contact sheet", ROOT / "docs" / "crystal_palette.png")


if __name__ == "__main__":
    main()
