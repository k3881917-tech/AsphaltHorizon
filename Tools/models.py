"""Export static Quick Look copies from the game's LOD0 buffers.
Run bash Tools/test.sh --mesh first. Requires numpy and usd-core.
The app renders its original data, these files have fixed preview materials.
"""

from pathlib import Path
import tempfile, shutil, sys, zipfile, struct
import numpy as np
from pxr import Sdf, Usd, UsdGeom, UsdShade, UsdUtils, Vt, Gf

NAMES = [
    "GroupC_55",
    "Skyline_R34",
    "Vector_X",
    "Model_S",
    "F40",
    "Drift_Pickup",
    "RX7_FD",
]
T = Sdf.ValueTypeNames


def material(stage, path, key):
    kind = int(key[0])
    rgb = np.clip(key[1:4], 0, 1) ** 2.2
    surf = UsdShade.Material.Define(stage, path)
    shader = UsdShade.Shader.Define(stage, path + "/Surface")
    shader.CreateIdAttr("UsdPreviewSurface")
    surf.CreateSurfaceOutput().ConnectToSource(shader.ConnectableAPI(), "surface")
    diffuse = shader.CreateInput("diffuseColor", T.Color3f)
    if kind == 5:
        uv = UsdShade.Shader.Define(stage, path + "/Coordinates")
        uv.CreateIdAttr("UsdPrimvarReader_float2")
        uv.CreateInput("varname", T.String).Set("st")
        tex = UsdShade.Shader.Define(stage, path + "/Atlas")
        tex.CreateIdAttr("UsdUVTexture")
        tex.CreateInput("file", T.Asset).Set(Sdf.AssetPath("atlas.png"))
        tex.CreateInput("sourceColorSpace", T.Token).Set("sRGB")
        tex.CreateInput("st", T.Float2).ConnectToSource(uv.ConnectableAPI(), "result")
        diffuse.ConnectToSource(tex.ConnectableAPI(), "rgb")
    else:
        diffuse.Set(Gf.Vec3f(*map(float, rgb)))
    shader.CreateInput("metallic", T.Float).Set(float(key[5]))
    shader.CreateInput("roughness", T.Float).Set(float(key[4]))
    if kind == 22:
        shader.CreateInput("opacity", T.Float).Set(0.64)
    if kind in [2, 11, 14, 15, 16, 17, 18]:
        shader.CreateInput("clearcoat", T.Float).Set(0.69)
        shader.CreateInput("clearcoatRoughness", T.Float).Set(0.118)
    if key[6] > 0:
        shader.CreateInput("emissiveColor", T.Color3f).Set(
            Gf.Vec3f(*map(float, rgb * key[6]))
        )
    return surf


def group_labels(data):
    center = data.mean(axis=1)
    records = data[:, 0, [3, 8, 9, 10, 11, 12, 13]].copy()
    x, y, z = center[:, 0:3].T
    x = np.abs(x)
    kind = records[:, 0]
    # Bake livery per face. Metal evaluates these boundaries at fragment precision.
    bands = (z * 0.46 + y * 0.725 - x * 0.11 + 0.18) % 1.0
    mask = np.minimum(bands, 0.397 - bands)
    mask = np.where((np.abs(z) < 0.92) & (x > 0.88), 0.324 - y, mask)
    mask = np.where(z < -1.02, x - (0.296 + np.clip(z + 2.42, 0, 1.3) * 0.132), mask)
    records[(kind == 2) & (mask > 0), 1:4] = [0.018, 0.414, 0.231]
    records[(kind == 2) & (np.abs(mask) < 0.014), 1:4] = 0.975
    u, v = center[:, 14:16].T
    radius = np.hypot(np.abs(u - 0.5) - 0.219, (v - 0.52) * 0.45)
    radius = np.where(
        kind == 14,
        np.hypot(np.minimum(abs(x - 0.543), abs(x - 0.724)), y - 0.407) / 0.42,
        radius,
    )
    radius = np.where(kind == 18, np.hypot(x - 0.676, y - 0.473) / 0.48, radius)
    radius = np.where(
        kind == 17, np.hypot((u - 0.5) * 0.68, abs(v - 0.52) - 0.221), radius
    )
    radius = np.where(
        kind == 16,
        np.minimum(abs(v - 0.69 - 0.18 * u), abs(u - 0.82 - 0.16 * v)) * 3.2,
        radius,
    )
    lens = (kind >= 14) & (kind <= 18)
    records[lens & (radius < 0.198), 1:4] = [0.48, 0.54, 0.64]
    core = lens & (
        (radius < 0.147)
        | ((kind == 17) & (np.minimum(abs(u - 0.849), abs(v - 0.85)) < 0.045))
    )
    records[core, 1:4] = [0.81, 0.92, 1.0]
    records[core & (kind == 14), 1:4] = [1.0, 0.854, 0.597]
    records[core, 6] = 1.64
    return np.unique(records.round(4), axis=0, return_inverse=True)


def write_car(index, name, folder, out):
    data = np.fromfile(f"/tmp/vehicle{index}.bin", dtype="<f4").reshape(-1, 3, 16)
    assert np.isfinite(data).all()
    props, labels = group_labels(data)
    labels = labels.ravel()
    scene = folder / (name + ".usdc")
    stage = Usd.Stage.CreateNew(str(scene))
    root = UsdGeom.Xform.Define(stage, "/Vehicle")
    stage.SetDefaultPrim(root.GetPrim())
    UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
    UsdGeom.SetStageMetersPerUnit(stage, 1.0)
    UsdGeom.Scope.Define(stage, "/Vehicle/Looks")
    UsdGeom.Scope.Define(stage, "/Vehicle/Parts")
    if index == 2:
        root.GetPrim().SetDocumentation(
            Path("Resources/Credits.txt").read_text().split("Poly Haven")[0]
        )
    for i, rec in enumerate(props):
        part = data[labels == i]
        surf = material(stage, f"/Vehicle/Looks/Mat_{i}", rec)
        geom = UsdGeom.Mesh.Define(stage, f"/Vehicle/Parts/Part_{i}")
        points = part[:, :, :3]
        normal = part[:, :, 4:7]
        # Correct winding where Swift grid normals had been explicitly flipped.
        face = np.cross(points[:, 1] - points[:, 0], points[:, 2] - points[:, 0])
        backward = (face * normal.mean(axis=1)).sum(axis=1) < 0
        part[backward] = part[backward, ::-1]
        rows = part.reshape(-1, 16)[:, [0, 1, 2, 4, 5, 6, 14, 15]]
        if rec[0] != 5:
            rows[:, 6:] = 0
        unique, indices = np.unique(rows, axis=0, return_inverse=True)
        pos = Vt.Vec3fArray.FromNumpy(unique[:, :3].copy())
        geom.CreatePointsAttr(pos)
        geom.CreateExtentAttr(UsdGeom.PointBased.ComputeExtent(pos))
        geom.CreateNormalsAttr(Vt.Vec3fArray.FromNumpy(unique[:, 3:6].copy()))
        geom.SetNormalsInterpolation(UsdGeom.Tokens.vertex)
        geom.CreateFaceVertexCountsAttr(
            Vt.IntArray.FromNumpy(np.full(len(part), 3, dtype="i4"))
        )
        geom.CreateFaceVertexIndicesAttr(
            Vt.IntArray.FromNumpy(indices.ravel().astype("i4"))
        )
        geom.CreateSubdivisionSchemeAttr(UsdGeom.Tokens.none)
        geom.CreateDoubleSidedAttr(True)
        if rec[0] == 5:
            uv = unique[:, 6:].copy()
            uv[:, 1] = 1 - uv[:, 1]
            UsdGeom.PrimvarsAPI(geom).CreatePrimvar(
                "st", T.TexCoord2fArray, UsdGeom.Tokens.vertex
            ).Set(Vt.Vec2fArray.FromNumpy(uv))
        UsdShade.MaterialBindingAPI.Apply(geom.GetPrim()).Bind(surf)
    stage.GetRootLayer().Save()
    archive = out / (name + ".usdz")
    assert UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(str(scene)), str(archive))
    # Reopen the archive, check all faces, material bindings, texture and USDZ alignment.
    verify = Usd.Stage.Open(str(archive))
    assert verify.GetDefaultPrim().GetName() == "Vehicle"
    count = 0
    for prim in verify.Traverse():
        if prim.IsA(UsdGeom.Mesh):
            mesh = UsdGeom.Mesh(prim)
            count += len(mesh.GetFaceVertexCountsAttr().Get())
            assert UsdShade.MaterialBindingAPI(prim).ComputeBoundMaterial()[0]
            idx = mesh.GetFaceVertexIndicesAttr().Get()
            assert 0 <= min(idx) <= max(idx) < len(mesh.GetPointsAttr().Get())
    assert len(data) == count
    with archive.open("rb") as f, zipfile.ZipFile(archive) as z:
        assert z.testzip() is None
        if 5 in props[:, 0]:
            assert any(Path(part).name == "atlas.png" for part in z.namelist())
            assert all(
                p.GetAttribute("inputs:file").Get().resolvedPath
                for p in verify.Traverse()
                if p.GetName() == "Atlas"
            )
        for item in z.infolist():
            assert item.compress_type == zipfile.ZIP_STORED
            f.seek(item.header_offset + 26)
            assert (
                item.header_offset + 30 + sum(struct.unpack("<HH", f.read(4)))
            ) % 64 == 0
    print(
        name,
        count,
        "triangles",
        len(props),
        "materials",
        archive.stat().st_size,
        "bytes",
        flush=True,
    )


if __name__ == "__main__":
    out = Path(
        sys.argv[1] if len(sys.argv) > 1 else "/tmp/AsphaltHorizon-USDZ"
    ).resolve()
    out.mkdir(parents=True, exist_ok=True)
    shutil.copyfile("Resources/Credits.txt", out / "Credits.txt")
    with tempfile.TemporaryDirectory() as work:
        folder = Path(work)
        shutil.copyfile("Resources/atlas.png", folder / "atlas.png")
        for i, name in enumerate(NAMES):
            write_car(i, name, folder, out)
