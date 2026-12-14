"""Static project/resource check. Install openstep-parser to run separately."""

from openstep_parser import OpenStepDecoder
from pathlib import Path
import json, plistlib, xml.etree.ElementTree as ET, re

proj = Path("AsphaltHorizon.xcodeproj")
with (proj / "project.pbxproj").open() as fp:
    data = OpenStepDecoder.ParseFromFile(fp)
objs = data["objects"]
project = objs[data["rootObject"]]
(target_id,) = project["targets"]
target = objs[target_id]
assert target["name"] == "AsphaltHorizon"
scheme = ET.parse(next(proj.glob("xcshareddata/xcschemes/*.xcscheme")))
assert {e.attrib["BlueprintIdentifier"] for e in scheme.iter("BuildableReference")} == {
    target_id
}
files = {}


def walk(group, root):
    for k in objs[group]["children"]:
        obj = objs[k]
        path = root / obj.get("path", "")
        if obj["isa"] == "PBXGroup":
            walk(k, path)
        elif obj.get("sourceTree") != "BUILT_PRODUCTS_DIR":
            assert path.exists(), path
            files[k] = path


walk(project["mainGroup"], Path("."))
for k in target["buildPhases"]:
    phase = objs[k]
    items = [files[objs[f]["fileRef"]] for f in phase["files"]]
    assert len(items) == len(set(items))
    if phase["isa"] == "PBXSourcesBuildPhase":
        assert set(items) == {
            p for p in Path(".").glob("*/*.swift") if "Tests" not in p.parts
        } | {Path("Shaders/Racing.metal")}
    if phase["isa"] == "PBXResourcesBuildPhase":
        assert set(items) == {
            p for p in Path("Resources").iterdir() if not p.name.startswith(".")
        }
    print(phase["isa"], len(items))
shaders = Path("Shaders/Racing.metal").read_text()
renderer = Path("CoreEngine/Renderer.swift").read_text()
pairs = re.findall(r'pipeline\("([A-Za-z]+)", "([A-Za-z]+)"', renderer)
assert len(pairs) == 5 and len(set(pairs)) == 4
for v, f in pairs:
    assert re.search(r"vertex \w+ " + v + r"\(", shaders) and re.search(
        r"fragment \w+ " + f + r"\(", shaders
    )
for name in [
    "App/Info.plist",
    "Resources/PrivacyInfo.xcprivacy",
    "Tools/ExportOptions.plist",
]:
    with open(name, "rb") as fp:
        assert plistlib.load(fp)
print("Scheme, resources, shader entry points and property lists OK")

launch = plistlib.loads(Path("App/Info.plist").read_bytes())["UILaunchScreen"][
    "UIImageName"
]
images = Path("Resources/Assets.xcassets") / (launch + ".imageset")
for item in json.loads((images / "Contents.json").read_text())["images"]:
    assert (images / item["filename"]).read_bytes().startswith(b"\x89PNG")
assert 'Image("' + launch + '")' in Path("UI/LoadingView.swift").read_text()
print("Launch screen and SwiftUI loading asset OK")
