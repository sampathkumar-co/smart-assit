"""Generate the original campus textures. Requires Pillow and NumPy."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUTPUT = Path(__file__).resolve().parents[1] / "assets" / "campus"
RANDOM = np.random.default_rng(625)


def noise(width, height, columns, rows):
    samples = RANDOM.integers(0, 256, (rows, columns), dtype=np.uint8)
    stretched = Image.fromarray(samples).resize((width, height), Image.Resampling.BICUBIC)
    return (np.asarray(stretched, dtype=float) - 127.5) / 127.5


def tone(base, variation):
    return Image.fromarray(np.clip(np.array(base) + variation[..., None], 0, 255).astype("uint8"))


def stone():
    width, height = 1024, 3072
    variation = noise(width, height, 42, 105) * 13 + noise(width, height, 205, 512) * 9
    variation += noise(width, height, width, height) * 5
    photo = tone((169, 155, 139), variation)
    draw = ImageDraw.Draw(photo)
    for row in range(33):
        y = round(row * height / 32)
        draw.line((0, y, width, y), fill="#84796d", width=3)
        if y + 3 < height:
            draw.line((0, y + 3, width, y + 3), fill="#baaa97")
        for col in range(11):
            x = round((col + (row % 2) * .5) * width / 10)
            draw.line((x, y, x, y + height / 32), fill="#8b7f73", width=2)

    def uv(x, z):
        return ((x + 3.6) * width / 7.2, (z + 15) * height / 22)

    # Daylight is painted into the floor's albedo. Window mullions leave gaps
    # between the warm panes, and the shadow mask softens their edges.
    light = Image.new("L", photo.size)
    brush = ImageDraw.Draw(light)
    for bay in range(5):
        z = 4.8 - bay * 4.4
        for pane in range(4):
            edge = z + pane * .70
            brush.polygon([uv(3.45, edge), uv(3.45, edge + .59),
                           uv(-.75, edge + 1.79), uv(-.75, edge + 1.20)], fill=217)
    light = light.filter(ImageFilter.GaussianBlur(4))
    colour = np.asarray(photo, dtype=float)
    mask = np.asarray(light, dtype=float) / 255
    edge_shade = np.clip(np.minimum(np.arange(width), width - 1 - np.arange(width)) / 85, 0, 1)
    colour *= (.84 + .13 * edge_shade)[None, :, None]
    colour += mask[..., None] * np.array([57, 47, 31])
    Image.fromarray(np.clip(colour, 0, 255).astype("uint8")).save(OUTPUT / "floor.jpg", quality=87)


def oak():
    width, height = 256, 512
    x = np.arange(width)[None, :]
    waves = np.sin(x * .72 + noise(width, height, 10, 6) * 2.3)
    grain = noise(width, height, 112, 7) * 20 + noise(width, height, 30, 11) * 13
    image = tone((177, 127, 82), waves * 6 + grain)
    image.save(OUTPUT / "oak.jpg", quality=91)


def garden():
    width, height = 768, 352
    y = np.arange(height)[:, None]
    color = np.stack((162 + y * .18, 198 + y * .10, 221 + y * .02), axis=-1)
    image = Image.fromarray(np.broadcast_to(color, (height, width, 3)).astype("uint8"))
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 177, width, height), fill="#a4ad80")
    for left in (70, 343, 581):
        draw.rectangle((left, 103, left + 218, 258), fill="#c9c1ac")
        for x in range(left + 13, left + 200, 37):
            for top in (128, 184):
                draw.rectangle((x, top, x + 22, top + 33), fill="#718b98")
        draw.rectangle((left, 101, left + 218, 112), fill="#aaa692")
    for x in (38, 274, 487, 706):
        draw.rectangle((x - 7, 144, x + 7, 326), fill="#796c50")
        for _ in range(85):
            dx, dy = RANDOM.normal(0, (43, 35))
            r = int(RANDOM.integers(9, 29))
            green = int(RANDOM.integers(105, 174))
            draw.ellipse((x+dx-r, 123+dy-r, x+dx+r, 123+dy+r),
                         fill=(green-34, green, green-63))
    image.filter(ImageFilter.GaussianBlur(1.5)).save(OUTPUT / "courtyard.jpg", quality=89)


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    stone()
    oak()
    garden()
