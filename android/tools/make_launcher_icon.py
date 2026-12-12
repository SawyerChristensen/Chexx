#!/usr/bin/env python3
"""Writes the Android launcher icon from the iOS icon's own layers (HexChess/Resources/HCLiquidGlass.icon).

The iOS icon is the king, in outline over a white fill, on three shades of hexagon. Android's
adaptive icon is the same in two layers, each 108dp across of which a launcher shows the middle
72dp at most, under a mask of its own (a circle, a squircle), and may slide one over the other:

    background   the hexagons, drawn again from the iOS layer's colours so that they go on past
                 the edge of the iOS picture to the edge of the canvas
    foreground   the king, the size he is on the iPhone's icon when the picture fills the 72dp
    monochrome   the king's shape alone, for themed icons

Run again if the iOS icon changes (needs Pillow):

    python3 tools/make_launcher_icon.py
"""
import math
import os

from PIL import Image, ImageChops, ImageDraw

here = os.path.dirname(os.path.abspath(__file__))
repo = os.path.abspath(os.path.join(here, "..", ".."))
layers = os.path.join(repo, "HexChess", "Resources", "HCLiquidGlass.icon", "Assets")
out = os.path.join(here, "..", "app", "src", "main", "res", "drawable-xxxhdpi")

# xxxhdpi: 4 pixels a dp. The iOS picture, 1024 across, is the 72dp a launcher shows.
CANVAS = 108 * 4
SHOWN = 72 * 4
SCALE = SHOWN / 1024
OVERSAMPLE = 4


def layer(name):
    return Image.open(os.path.join(layers, name)).convert("RGBA")


def background():
    """The hexagons: the middle one, and round it light and dark by turns, as the iOS layer has them."""
    tiles = layer("HexChessIcon2.png")
    middle = tiles.getpixel((512, 512))
    light = tiles.getpixel((512, 24))      # the hexagon above
    dark = tiles.getpixel((512, 1000))     # the hexagon below
    shades = [middle, light, dark]
    # The middle hexagon's corner-to-corner width in the iOS layer.
    row = [x for x in range(1024) if tiles.getpixel((x, 512)) == middle]
    radius = (row[-1] - row[0] + 1) / 2 * SCALE * OVERSAMPLE
    size = CANVAS * OVERSAMPLE
    picture = Image.new("RGBA", (size, size), middle)
    draw = ImageDraw.Draw(picture)
    for q in range(-3, 4):
        for r in range(-3, 4):
            cx = size / 2 + 1.5 * radius * q
            cy = size / 2 + math.sqrt(3) * radius * (r + q / 2)
            corners = [(cx + radius * math.cos(math.radians(60 * k)), cy + radius * math.sin(math.radians(60 * k)))
                       for k in range(6)]
            draw.polygon(corners, fill=shades[(q - r) % 3])
    return picture.resize((CANVAS, CANVAS), Image.LANCZOS)


def placed(picture):
    """An iOS layer at the size and place it has when the icon fills the 72dp shown."""
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    small = picture.resize((SHOWN, SHOWN), Image.LANCZOS)
    canvas.alpha_composite(small, ((CANVAS - SHOWN) // 2, (CANVAS - SHOWN) // 2))
    return canvas


def main():
    os.makedirs(out, exist_ok=True)
    white, outline = layer("HexChessIconWhite.png"), layer("HexChessIcon.png")
    king = Image.alpha_composite(white, outline)
    background().save(os.path.join(out, "ic_launcher_background.png"))
    placed(king).save(os.path.join(out, "ic_launcher_foreground.png"))
    # The shape alone: wherever either layer has any ink, in white for the launcher to tint.
    shape = ImageChops.lighter(white.getchannel("A"), outline.getchannel("A"))
    mono = Image.new("RGBA", king.size, (255, 255, 255, 0))
    mono.putalpha(shape)
    placed(mono).save(os.path.join(out, "ic_launcher_monochrome.png"))


if __name__ == "__main__":
    main()
