"""Fetch the credited input assets for Tools/import.py, checking archive integrity."""

import json, subprocess, hashlib, sys
from pathlib import Path

out = Path(sys.argv[1])
out.mkdir(exist_ok=True, parents=True)


def get(url):
    return subprocess.check_output(
        ["curl", "-fsSL", "--max-time", "90", "--retry", "2", url]
    )


def save(path, src):
    data = get(src["url"])
    if hashlib.md5(data).hexdigest() != src["md5"]:
        raise ValueError(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


car = get(
    "https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/main/Models/CarConcept/glTF-Binary/CarConcept.glb"
)
if (
    hashlib.sha256(car).hexdigest()
    != "c272098089d78c5cd9fd9f24ff50ee8acf8d932c55f2d55fc10adb6c8998966b"
):
    raise ValueError(
        "Upstream model changed. Verify the asset notice before reimporting."
    )
(out / "car.glb").write_bytes(car)
b = json.loads(get("https://api.polyhaven.com/files/concrete_road_barrier"))["gltf"][
    "1k"
]["gltf"]
save(out / "bar.gltf", b)
for name, source in b["include"].items():
    if name.startswith("textures/") or name == "concrete_road_barrier.bin":
        save(
            out
            / ("textures" if name.startswith("textures/") else "")
            / Path(name).name,
            source,
        )
tex = json.loads(get("https://api.polyhaven.com/files/flower_scattered_asphalt"))
for src, f in [("Diffuse", "road.jpg"), ("nor_gl", "normal.jpg"), ("arm", "arm.jpg")]:
    save(out / f, tex[src]["1k"]["jpg"])
