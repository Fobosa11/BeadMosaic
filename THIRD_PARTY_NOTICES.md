# Third-party notices

## Fonts

- **Fredoka** — SIL Open Font License 1.1.
  Full text: `assets/fonts/OFL-Fredoka.txt`.
- **Nunito** — SIL Open Font License 1.1.
  Full text: `assets/fonts/OFL-Nunito.txt`.

Both families are bundled as static TTF instances generated locally with
fontTools from the Google Fonts variable originals. No fonts are downloaded at
runtime.

## Crystal artwork

- The source ruby cut-out (`assets/crystals/crystal_source.jpg`) was supplied by
  the project owner as the art direction asset for this game.
- The transparent neutral facet base and the tinted palette PNGs in
  `assets/crystals/` were generated locally by
  `tools/build_crystal_assets.py`. They are original derivative assets made for
  this project from the supplied source.
- The contact sheet used in documentation is `docs/crystal_palette.png`.

## Engine

- **Godot Engine 4.7.2** — MIT License, https://godotengine.org.
  The export templates are not part of this repository.

## Level contours

`levels/level_01.json`, `levels/level_02.json`, and `levels/gem.svg` are original
sample contours generated/edited for this project. The character shapes are
loosely inspired by the bead-art reference montage supplied by the project
owner, but the geometry is original and procedural.

## No network assets

The runtime does not request any URL. There are no remote fonts, remote images,
ads, analytics, or tracking SDKs. The only Android permission in the debug
preset is `android.permission.VIBRATE`; Internet is explicitly disabled.
