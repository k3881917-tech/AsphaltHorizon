"""Rebuild the eight-cell UV atlas using Pillow and Noto Sans CJK."""

from PIL import Image, ImageFont, ImageDraw

img = Image.new("RGB", (2048, 2048))


def label(txt, y, width, height, fg, style="BoldOblique"):
    path = (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-" + style + ".ttf"
        if style
        else "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc"
    )
    f = ImageFont.truetype(path, 195)
    a, b, c, d = f.getbbox(txt)
    mask = Image.new("L", (c - a, d - b))
    ImageDraw.Draw(mask).text((-a, -b), txt, font=f, fill=255)
    tile.paste(
        fg,
        ((1024 - width) // 2, y, (1024 + width) // 2, y + height),
        mask.resize((width, height), Image.Resampling.LANCZOS),
    )


for i, (bg, fg, t, sub) in enumerate(
    [
        ("#fffdf3", "#0e1017", "55", "GROUP C   /   TOKYO"),
        ("#0c171e", "#ff5523", "HINODE", "ENDURANCE   •   055"),
        ("#ff521d", "#122557", "HORIZON", "PERFORMANCE  LABS"),
        ("#141922", "#f6f7ff", "KZ  98", "品川   ・   早"),
        ("#ff2259", "#fff1ed", "渋谷", "SHIBUYA    /   03"),
        ("#1f2e62", "#32fdff", "湾岸", "BAY   EXPRESS"),
        ("#ffb829", "#112a41", "首都高", "SHUTO   /   C1"),
        ("#152330", "#ff869b", "桜峠", "SAKURA   PASS"),
    ]
):
    tile = Image.new("RGB", (1024, 512), bg)
    label(
        t,
        48 if i else 98,
        846 if i else 830,
        298 if i else 362,
        fg,
        None if i >= 4 else "BoldOblique",
    )
    label(sub, 390 if i else 25, 828, 59 if i else 46, fg, None if i == 3 else "Bold")
    img.paste(tile, ((i % 2) * 1024, (i // 2) * 512))
img.save("Resources/atlas.png")
