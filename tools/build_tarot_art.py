#!/usr/bin/env python3
"""Finish AI tarot source art into a consistent native pixel-card set.

This tool is deliberately offline: it reads the project manifest and source
PNGs, then writes finished game art and review artifacts. It never modifies
the source images or game rules.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "art-source" / "tarot-2026-11-05" / "manifest.json"
NATIVE_SIZE = (96, 160)
SCENE_SIZE = (80, 116)
SCENE_ORIGIN = (8, 18)
TITLE_BAND = (139, 154)
PREVIEW_SCALE = 8

# Fixed 40-color palette with low-saturation tarot colors and expanded violets,
# skin, sky, and gold. The final four shades are reserved for the frame/text.
PALETTE_COLORS = [
    (15, 22, 37), (24, 34, 52), (35, 47, 64), (48, 61, 76),
    (62, 76, 88), (78, 91, 99), (97, 108, 108), (121, 128, 118),
    (149, 149, 128), (180, 172, 143), (207, 196, 162), (230, 218, 184),
    (246, 235, 205), (111, 72, 55), (145, 94, 59), (178, 119, 67),
    (207, 151, 81), (229, 186, 111), (111, 50, 48), (151, 58, 48),
    (190, 71, 53), (218, 102, 65), (64, 85, 70), (83, 112, 83),
    (109, 137, 99), (65, 81, 105), (82, 104, 132), (111, 132, 151),
    (79, 58, 104), (110, 77, 143), (147, 105, 175), (185, 125, 98),
    (222, 167, 129), (137, 180, 196), (68, 140, 139), (236, 194, 102),
    (11, 17, 29), (216, 176, 95), (239, 224, 184), (47, 40, 37),
]
INK = (11, 17, 29)
GOLD = (216, 176, 95)
PARCHMENT = (239, 224, 184)
PALETTE_FLAT = [channel for color in PALETTE_COLORS for channel in color]
PALETTE_FLAT += list(PALETTE_COLORS[-1]) * ((768 - len(PALETTE_FLAT)) // 3)
SAFE_ID = re.compile(r"^[a-z0-9][a-z0-9_-]*$")
ROMAN_GLYPHS = {
    "0": (".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."),
    "I": ("###", ".#.", ".#.", ".#.", ".#.", ".#.", "###"),
    "V": ("#...#", "#...#", "#...#", ".#.#.", ".#.#.", "..#..", "..#.."),
    "X": ("#...#", ".#.#.", "..#..", "..#..", "..#..", ".#.#.", "#...#"),
}
BACKS = (
    {"id": "tarot_back", "source": "art-source/tarot-2026-11-05/raw/tarot_back.png",
     "output": "game/assets/art/tarot/tarot_back.png", "size": (96, 160)},
    {"id": "ordinary_back", "source": "art-source/tarot-2026-11-05/raw/ordinary_back.png",
     "output": "game/assets/art/card_backs/ordinary_back.png", "size": (100, 141)},
)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def checked_path(root: Path, value: str, description: str) -> Path:
    path = (root / value).resolve()
    try:
        path.relative_to(root.resolve())
    except ValueError as exc:
        raise ValueError(f"{description} must stay inside project root: {value}") from exc
    return path


def load_cards(manifest_path: Path) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    try:
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise ValueError(f"cannot read manifest {manifest_path}: {exc}") from exc
    cards = data.get("cards")
    if not isinstance(cards, list) or not cards:
        raise ValueError("manifest must contain a non-empty cards array")
    seen: set[str] = set()
    for card in cards:
        if not isinstance(card, dict):
            raise ValueError("every manifest card must be an object")
        card_id = card.get("id")
        if not isinstance(card_id, str) or not SAFE_ID.fullmatch(card_id):
            raise ValueError(f"invalid card id: {card_id!r}")
        if card_id in seen:
            raise ValueError(f"duplicate card id: {card_id}")
        seen.add(card_id)
        for key in ("name", "roman", "source"):
            if not isinstance(card.get(key), str) or not card[key].strip():
                raise ValueError(f"card {card_id} needs a non-empty {key}")
    return data, cards


def rgb_palette() -> Image.Image:
    palette_image = Image.new("P", (1, 1))
    palette_image.putpalette(PALETTE_FLAT)
    return palette_image


def contain_scene(source: Image.Image) -> Image.Image:
    source = source.convert("RGB")
    source.thumbnail(SCENE_SIZE, Image.Resampling.NEAREST)
    canvas = Image.new("RGB", SCENE_SIZE, PALETTE_COLORS[0])
    canvas.paste(source, ((SCENE_SIZE[0] - source.width) // 2,
                          (SCENE_SIZE[1] - source.height) // 2))
    return canvas.quantize(palette=rgb_palette(), dither=Image.Dither.NONE).convert("RGB")


def draw_roman(image: Image.Image, text: str, y: int = 6) -> None:
    text = text.upper()
    if not text or any(char not in ROMAN_GLYPHS for char in text):
        raise ValueError(f"unsupported Roman glyph sequence: {text!r}")
    glyphs = [ROMAN_GLYPHS[char] for char in text]
    widths = [len(glyph[0]) for glyph in glyphs]
    total_width = sum(widths) + len(widths) - 1
    x = (NATIVE_SIZE[0] - total_width) // 2
    draw = ImageDraw.Draw(image)
    for glyph, width in zip(glyphs, widths):
        for row, line in enumerate(glyph):
            for col, pixel in enumerate(line):
                if pixel == "#":
                    draw.point((x + col, y + row), fill=INK)
        x += width + 1


def draw_binary_text(image: Image.Image, text: str, *, font_path: Path,
                     color: tuple[int, int, int]) -> None:
    draw = ImageDraw.Draw(image)
    font = ImageFont.truetype(str(font_path), size=16)
    font.set_variation_by_axes([600])
    bounds = draw.textbbox((0, 0), text, font=font, stroke_width=0)
    width, height = bounds[2] - bounds[0], bounds[3] - bounds[1]
    mask = Image.new("L", (max(1, width), max(1, height)), 0)
    ImageDraw.Draw(mask).text((-bounds[0], -bounds[1]), text, font=font, fill=255)
    # A binary glyph mask keeps native text edges crisp without gray fringes.
    mask = mask.point(lambda value: 255 if value >= 128 else 0)
    ink_bounds = mask.getbbox()
    if ink_bounds:
        mask = mask.crop(ink_bounds)
    width, height = mask.size
    if width > 82 or height > TITLE_BAND[1] - TITLE_BAND[0] + 1:
        raise ValueError(f"title does not fit 16px title band: {text!r} ({width}x{height})")
    x = (NATIVE_SIZE[0] - width) // 2
    y = TITLE_BAND[0] + ((TITLE_BAND[1] - TITLE_BAND[0] + 1) - height) // 2
    image.paste(color, (x, y), mask)


def finish_card(card: dict[str, Any], source_path: Path, font_path: Path) -> Image.Image:
    with Image.open(source_path) as source:
        scene = contain_scene(source)
    result = Image.new("RGB", NATIVE_SIZE, PARCHMENT)
    result.paste(scene, SCENE_ORIGIN)

    draw = ImageDraw.Draw(result)
    # 1px dark outer edge, gold inner edge, with stepped corner cuts.
    draw.rectangle((0, 0, 95, 159), outline=INK, width=1)
    draw.rectangle((2, 2, 93, 157), outline=GOLD, width=1)
    draw.rectangle((4, 4, 91, 155), outline=INK, width=1)
    # Small stair-step corner accents inside the frame.
    for x, y, dx, dy in ((5, 5, 1, 1), (90, 5, -1, 1), (5, 154, 1, -1), (90, 154, -1, -1)):
        draw.point((x, y), fill=PARCHMENT)
        draw.point((x + dx, y), fill=GOLD)
        draw.point((x, y + dy), fill=GOLD)
    roman = str(card["roman"])
    draw_roman(result, roman, y=6)
    draw_binary_text(result, str(card["name"]), font_path=font_path, color=INK)
    # All colors remain members of the same fixed palette, with no transparency.
    return result.quantize(palette=rgb_palette(), dither=Image.Dither.NONE).convert("RGB")


def finish_back(source_path: Path, size: tuple[int, int]) -> Image.Image:
    with Image.open(source_path) as source:
        art = source.convert("RGB").resize(size, Image.Resampling.NEAREST)
    # Keep the upper half and mirror it by a half-turn to avoid doubled details.
    width, height = size
    half = height // 2
    upper = art.crop((0, 0, width, half))
    symmetric = Image.new("RGB", size)
    symmetric.paste(upper, (0, 0))
    symmetric.paste(upper.transpose(Image.Transpose.ROTATE_180), (0, height - half))
    if height % 2:
        middle = art.crop((0, half, width, half + 1))
        mirrored_middle = middle.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        symmetric.paste(Image.blend(middle, mirrored_middle, 0.5), (0, half))
    art = symmetric
    art = art.quantize(palette=rgb_palette(), dither=Image.Dither.NONE).convert("RGB")
    draw = ImageDraw.Draw(art)
    w, h = size
    draw.rectangle((0, 0, w - 1, h - 1), outline=INK, width=1)
    draw.rectangle((2, 2, w - 3, h - 3), outline=GOLD, width=1)
    draw.rectangle((4, 4, w - 5, h - 5), outline=INK, width=1)
    for x, y, dx, dy in ((5, 5, 1, 1), (w - 6, 5, -1, 1),
                         (5, h - 6, 1, -1), (w - 6, h - 6, -1, -1)):
        draw.point((x, y), fill=PARCHMENT)
        draw.point((x + dx, y), fill=GOLD)
        draw.point((x, y + dy), fill=GOLD)
    return art.quantize(palette=rgb_palette(), dither=Image.Dither.NONE).convert("RGB")


def write_zip(zip_path: Path, source_manifest: dict[str, Any], cards: list[dict[str, Any]],
              generated: list[dict[str, Any]], generated_backs: list[dict[str, Any]],
              root: Path) -> None:
    available = {item["id"] for item in generated}
    packaged_manifest = dict(source_manifest)
    packaged_manifest["cards"] = [card for card in cards if card["id"] in available]
    readme = (
        "# Tarot pixel art package\n\n"
        "Contains 22 finished 96x160 card fronts, a 96x160 tarot back, "
        "a 100x141 ordinary card back, and the corresponding manifest. "
        "Source art is kept separately and is not included.\n"
    )
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        archive.writestr("manifest.json", json.dumps(packaged_manifest, ensure_ascii=False,
                                                       indent=2) + "\n")
        archive.writestr("README.md", readme)
        for item in generated:
            archive.write(root / item["output"], f"tarot/{item['id']}.png")
        for item in generated_backs:
            archive.write(root / item["output"], item["output"].removeprefix("game/assets/art/"))
        archive.writestr("backs.json", json.dumps(generated_backs, ensure_ascii=False,
                                                    indent=2) + "\n")


def write_review_pages(root: Path, cards: list[dict[str, Any]],
                       generated: list[dict[str, Any]], generated_backs: list[dict[str, Any]]) -> None:
    review_dir = root / "docs" / "visual-review" / "tarot" / "review-pages"
    review_dir.mkdir(parents=True, exist_ok=True)
    for stale in review_dir.glob("page-*.png"):
        stale.unlink()
    items: list[tuple[str, Path, tuple[int, int]]] = []
    card_by_id = {card["id"]: card for card in cards}
    for item in generated:
        items.append((card_by_id[item["id"]]["name"], root / item["output"], tuple(item["size"])))
    for item in generated_backs:
        items.append((item["id"], root / item["output"], tuple(item["size"])))

    columns = rows = 2
    pad, gutter = 20, 16
    cell_w, cell_h = 416, 640
    for page_idx in range(0, len(items), columns * rows):
        subset = items[page_idx:page_idx + columns * rows]
        page = Image.new("RGB", (pad * 2 + columns * cell_w + gutter,
                                  pad * 2 + rows * cell_h + gutter), (20, 25, 34))
        for local_idx, (label, image_path, native_size) in enumerate(subset):
            with Image.open(image_path) as source:
                # Review at integer 4x. Ordinary backs keep their 100x141 ratio
                # and sit centered in the shared tarot-sized cell.
                enlarged = source.convert("RGB").resize(
                    (native_size[0] * 4, native_size[1] * 4), Image.Resampling.NEAREST)
            x = pad + (local_idx % columns) * (cell_w + gutter)
            y = pad + (local_idx // columns) * (cell_h + gutter)
            page.paste(enlarged, (x + (cell_w - enlarged.width) // 2,
                                  y + (cell_h - enlarged.height) // 2))
        page_number = page_idx // (columns * rows) + 1
        page.save(review_dir / f"page-{page_number:02d}.png", format="PNG", optimize=False)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--partial", action="store_true",
                        help="skip source images that have not arrived yet")
    parser.add_argument("--manifest", type=Path, default=MANIFEST,
                        help="manifest path, relative to the project root or absolute")
    parser.add_argument("--root", type=Path, default=ROOT,
                        help="project root (defaults to this script's project)")
    args = parser.parse_args()
    root = args.root.resolve()
    manifest_path = args.manifest if args.manifest.is_absolute() else root / args.manifest
    manifest_path = manifest_path.resolve()
    try:
        manifest, cards = load_cards(manifest_path)
        font_path = checked_path(root, "game/assets/fonts/NotoSansSC.ttf", "font path")
        if not font_path.is_file():
            raise ValueError(f"font not found: {font_path}")
        sources: dict[str, Path] = {}
        missing: list[str] = []
        for card in cards:
            source_path = checked_path(root, card["source"], f"source for {card['id']}")
            if not source_path.is_file():
                missing.append(card["id"])
            else:
                sources[card["id"]] = source_path
        back_sources: dict[str, Path] = {}
        missing_backs: list[str] = []
        for back in BACKS:
            source_path = checked_path(root, back["source"], f"source for {back['id']}")
            if source_path.is_file():
                back_sources[back["id"]] = source_path
            else:
                missing_backs.append(back["id"])
        if (missing or missing_backs) and not args.partial:
            missing_all = missing + missing_backs
            raise ValueError("missing source image(s): " + ", ".join(missing_all) +
                             " (use --partial to skip them)")
        if not sources and not back_sources:
            raise ValueError("no source images are available")
        native_dir = root / "game" / "assets" / "art" / "tarot"
        review_dir = root / "docs" / "visual-review" / "tarot"
        native_dir.mkdir(parents=True, exist_ok=True)
        review_dir.mkdir(parents=True, exist_ok=True)
        generated: list[dict[str, Any]] = []
        generated_backs: list[dict[str, Any]] = []
        sheet_cells: list[Image.Image] = []
        for card in cards:
            source_path = sources.get(card["id"])
            if source_path is None:
                continue
            finished = finish_card(card, source_path, font_path)
            native_path = native_dir / f"{card['id']}.png"
            review_path = review_dir / f"{card['id']}.png"
            finished.save(native_path, format="PNG", optimize=False)
            finished.resize((NATIVE_SIZE[0] * PREVIEW_SCALE,
                            NATIVE_SIZE[1] * PREVIEW_SCALE), Image.Resampling.NEAREST).save(
                                review_path, format="PNG", optimize=False)
            with Image.open(source_path) as source_image:
                source_size = list(source_image.size)
            generated.append({
                "id": card["id"],
                "source": Path(card["source"]).as_posix(),
                "source_sha256": sha256(source_path),
                "source_size": source_size,
                "output": native_path.relative_to(root).as_posix(),
                "output_sha256": sha256(native_path),
                "size": list(finished.size),
                "unique_colors": len(finished.getcolors(maxcolors=257) or []),
            })
            sheet_cells.append(finished.resize((192, 320), Image.Resampling.NEAREST))

        for back in BACKS:
            source_path = back_sources.get(back["id"])
            if source_path is None:
                continue
            finished = finish_back(source_path, back["size"])
            output_path = root / back["output"]
            output_path.parent.mkdir(parents=True, exist_ok=True)
            finished.save(output_path, format="PNG", optimize=False)
            finished.resize((finished.width * PREVIEW_SCALE,
                             finished.height * PREVIEW_SCALE), Image.Resampling.NEAREST).save(
                                 review_dir / f"{back['id']}.png", format="PNG", optimize=False)
            with Image.open(source_path) as source_image:
                source_size = list(source_image.size)
            generated_backs.append({
                "id": back["id"], "source": back["source"],
                "source_sha256": sha256(source_path), "source_size": source_size,
                "output": back["output"],
                "output_sha256": sha256(output_path), "size": list(finished.size),
                "unique_colors": len(finished.getcolors(maxcolors=257) or []),
            })
            sheet_cells.append(finished.resize((finished.width * 2, finished.height * 2),
                                               Image.Resampling.NEAREST))

        # Six columns x four rows, with restrained dark background and gutters.
        columns, rows, gutter = 6, 4, 12
        cell_w, cell_h = 192, 320
        sheet = Image.new("RGB", (columns * cell_w + (columns + 1) * gutter,
                                   rows * cell_h + (rows + 1) * gutter), (20, 25, 34))
        for index, cell in enumerate(sheet_cells):
            x = gutter + (index % columns) * (cell_w + gutter)
            y = gutter + (index // columns) * (cell_h + gutter)
            cell.thumbnail((cell_w, cell_h), Image.Resampling.NEAREST)
            sheet.paste(cell, (x + (cell_w - cell.width) // 2,
                               y + (cell_h - cell.height) // 2))
        sheet.save(review_dir / "contact-sheet.png", format="PNG", optimize=False)

        zip_path = review_dir / "tarot-cards.zip"
        write_zip(zip_path, manifest, cards, generated, generated_backs, root)
        write_review_pages(root, cards, generated, generated_backs)
        report = {
            "manifest": manifest_path.relative_to(root).as_posix(),
            "expected_cards": len(cards),
            "generated_cards": len(generated),
            "missing_ids": missing,
            "generated_backs": generated_backs,
            "missing_backs": missing_backs,
            "native_size": list(NATIVE_SIZE),
            "scene_size": list(SCENE_SIZE),
            "scene_origin": list(SCENE_ORIGIN),
            "preview_size": [NATIVE_SIZE[0] * PREVIEW_SCALE,
                             NATIVE_SIZE[1] * PREVIEW_SCALE],
            "art_palette_colors": len(PALETTE_COLORS),
            "cards": generated,
        }
        (review_dir / "finish-report.json").write_text(
            json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"Finished {len(generated)} of {len(cards)} tarot cards.")
        if missing:
            print("Skipped missing sources: " + ", ".join(missing))
        print(f"Contact sheet: {review_dir / 'contact-sheet.png'}")
        return 0
    except (OSError, ValueError, KeyError, TypeError, zipfile.BadZipFile) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
