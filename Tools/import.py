"""blender -b -t 4 -P Tools/import.py -- <folder with car.glb, bar.gltf and .bin>"""

import bpy, sys, struct, os
from mathutils import Matrix

folder = sys.argv[-1]


# byte-space sRGB, roughness, metallic, emission, material id
def surface(name):
    if "Glass" in name:
        return 0x112534, 0.087, 0.58, 0, 3
    if "Paint 1" in name:
        return 0x428AFA, 0.19, 0.59, 0, 2
    if "Headlight" in name:
        return 0xE7FBFF, 0.15, 0.4, 4, 0
    if "Brakelight" in name:
        return 0xFF1828, 0.16, 0.4, 3, 0
    if "Mirror" in name:
        return 0xB6B8C2, 0.09, 1, 0, 0
    if "Interior 3" in name:
        return 0xCD2527, 0.56, 0.05, 0, 0
    if "concrete" in name.lower():
        return 0x898783, 0.78, 0, 0, 0
    return 0x22252C, 0.32, 0.5, 0, 0


def convert(file, ratios, base):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(folder, file))
    objs = [
        o
        for o in bpy.context.scene.objects
        if o.type == "MESH"
        and not o.name.startswith(("Wheel", "Mesh_", "BodyWindshieldWiper", "Axles"))
    ]
    for i, ratio in enumerate(ratios):
        data = bytearray()
        for o in objs:
            mod = o.modifiers.new("LOD", "DECIMATE")
            mod.ratio = ratio
            ob = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
            mesh = ob.to_mesh()
            mesh.transform(
                Matrix.Diagonal((-1, 1, -1, 1))
                @ Matrix.Rotation(-1.57079632679, 4, "X")
                @ ob.matrix_world
            )
            mesh.calc_loop_triangles()
            mats = [surface(m.name) for m in o.data.materials] or [surface("concrete")]
            vertices = [(tuple(v.co), tuple(v.normal)) for v in mesh.vertices]
            for f in mesh.loop_triangles:
                c, r, m, e, k = mats[f.material_index]
                rgb = tuple(((c >> s) & 255) / 255 for s in [16, 8, 0])
                for index in f.vertices:
                    p, n = vertices[index]
                    data += struct.pack("<16f", *p, k, *n, 1, *rgb, r, m, e, 0, 0)
            ob.to_mesh_clear()
            o.modifiers.remove(mod)
        print(base, i, len(data) // 192, "triangles")
        with open("Resources/%s%d.mesh" % (base, i), "wb") as out:
            out.write(data)


convert("car.glb", [0.85, 0.29, 0.07, 0.017], "vector")
convert("bar.gltf", [0.004], "barrier")
