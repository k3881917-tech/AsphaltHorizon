from PIL import Image, ImageDraw
import json

base = "Resources/Assets.xcassets/"
image = Image.new("RGB", (1024, 1024), "#0a1422")
d = ImageDraw.Draw(image)
for y in range(1024):
    d.line(
        (0, y, 1024, y),
        fill=tuple(
            int(a + (b - a) * y / 1024) for a, b in zip((6, 11, 26), (43, 38, 72))
        ),
    )
d.ellipse((227, 122, 797, 692), fill="#fc542d")
for i in range(8):
    y = 436 + i * 33
    d.rectangle((224, y, 801, y + 5 + i * 3), fill="#161931")
d.polygon(
    [(0, 720), (413, 528), (578, 528), (1024, 737), (1024, 1024), (0, 1024)],
    fill="#0a1422",
)
for x in [0, 1]:

    def poly(points, c):
        d.polygon([(1024 - p if x else p, y) for p, y in points], fill=c)

    poly(
        [
            (511, 377),
            (371, 377),
            (269, 530),
            (161, 555),
            (103, 629),
            (103, 788),
            (516, 788),
            (516, 377),
        ],
        "#caff40",
    )
    poly([(514, 401), (383, 404), (312, 521), (516, 516)], "#0a1422")
    poly(
        [
            (512, 544),
            (323, 557),
            (259, 600),
            (116, 608),
            (104, 686),
            (231, 711),
            (333, 646),
            (516, 647),
        ],
        "#f7ffeb",
    )
    poly([(136, 642), (323, 659), (377, 718), (139, 700)], "#091420")
    poly([(162, 657), (293, 669), (321, 689), (156, 681)], "#5aefff")
    poly([(324, 779), (398, 698), (522, 698), (522, 780)], "#0a1422")
    poly([(105, 803), (512, 803), (512, 827), (105, 827)], "#fc542d")
    poly([(275, 514), (202, 511), (194, 469), (261, 469)], "#caff40")
image.save(base + "AppIcon.appiconset/Horizon.png")
info = dict(version=1, author="xcode")
json.dump(dict(info=info), open(base + "Contents.json", "w"))
json.dump(
    dict(
        info=info,
        images=[
            dict(
                idiom="universal",
                platform="ios",
                size="1024x1024",
                filename="Horizon.png",
            )
        ],
    ),
    open(base + "AppIcon.appiconset/Contents.json", "w"),
)
