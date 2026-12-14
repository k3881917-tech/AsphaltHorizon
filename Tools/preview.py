"""Offline inspection only. Translates the fragment expressions to desktop GLSL.
Run Tools/test.sh --mesh on Linux first. Requires moderngl, Pillow, numpy, Mesa EGL."""

from PIL import Image
import moderngl as gl, numpy as np, re, os, subprocess
from functools import lru_cache

ctx = gl.create_standalone_context(backend="egl")
s = open("Shaders/Racing.metal").read()


def convert(code):
    code = code.replace("atan2(", "atan(").replace("discard_fragment()", "discard")
    code = code.replace("o.pos.xy", "gl_FragCoord.xy")
    code = code.replace(
        "mirrorMap.sample(screen,st+ripple)",
        "texture(mirrorMap,vec2(st.x,1.0-st.y)+ripple)",
    )
    code = re.sub(r"(\w+)\.sample\(\w+,", "texture(\\1,", code)
    return (
        code.replace("float2", "vec2")
        .replace("float3", "vec3")
        .replace("float4", "vec4")
    )


def block(a, b):
    return convert(s[s.index(a) : s.index(b, s.index(a))])


def main(name, until):
    code = block("fragment float4 " + name, until)
    return "void main()" + code[code.index("{") :].replace("return vec4(", "frag=vec4(")


common = """#version 330
struct Frame {mat4 vp,mirror,camera;vec4 env,view,fx,car,extra;};
uniform Frame f;
"""
full = common + """out Full {vec2 uv;} o;
void main(){ vec2 p=vec2(gl_VertexID==1?3.0:-1.0,gl_VertexID==2?3.0:-1.0);gl_Position=vec4(p,1,1);o.uv=p*0.5+0.5;}
"""
geom = (
    common
    + """in vec4 a,b,c,d;out Raster {vec4 world,normal,color,mat;vec3 local,localEye;} o;
uniform mat4 model;
void main(){vec4 w=model*vec4(a.xyz,1);gl_Position=f.vp*w;o.world=vec4(w.xyz,a.w);o.normal=vec4(mat3(model)*b.xyz,b.w);o.color=c;o.mat=d;o.local=a.xyz;o.localEye=transpose(mat3(model))*(f.camera[3].xyz-model[3].xyz);}
"""
)
sh = block("float hash21", "fragment float4 atmosphere") + block(
    "float3 shade", "fragment float4 material"
)
sky = ctx.program(
    vertex_shader=full,
    fragment_shader=common
    + "in Full {vec2 uv;} o;out vec4 frag;\n"
    + sh
    + main("atmosphere", "// Cook").replace("-ndc.y", "ndc.y"),
)
mat = ctx.program(
    vertex_shader=geom,
    fragment_shader=common
    + """in Raster {vec4 world,normal,color,mat;vec3 local,localEye;} o;
out vec4 frag;
uniform sampler2D road,normals,arm,atlas,mirrorMap;
"""
    + sh
    + main("material", "struct Particle"),
)
finish = ctx.program(
    vertex_shader=full,
    fragment_shader=common
    + """in Full {vec2 uv;} o;
out vec4 frag; uniform sampler2D scene;
void main()"""
    + convert(s[s.index("{", s.index("fragment float4 finish")) :])
    .replace("vec2(scene.get_width(),scene.get_height())", "vec2(textureSize(scene,0))")
    .replace("return vec4(", "frag=vec4(")
    .replace("vec2(0.5,0.46)", "vec2(0.5,0.54)"),
)
textures = []
for i, (k, name) in enumerate(
    [
        ("road", "road.jpg"),
        ("normals", "normal.jpg"),
        ("arm", "arm.jpg"),
        ("atlas", "atlas.png"),
    ]
):
    im = Image.open("Resources/" + name).convert("RGB")
    t = ctx.texture(im.size, 3, im.tobytes())
    t.build_mipmaps()
    t.use(i)
    textures.append(t)
    mat[k] = i
mat["mirrorMap"] = 4


@lru_cache(maxsize=12)
def vao(file, glass=False):
    data = open(file, "rb").read()
    if "vehicle" in file:
        verts = np.frombuffer(data, dtype="<f4").reshape(-1, 16)
        data = verts[(verts[:, 3] == 22) == glass].tobytes()
        if not data:
            return None
    return ctx.vertex_array(
        mat, [(ctx.buffer(data), "4f 4f 4f 4f", "a", "b", "c", "d")]
    )


world = vao("/tmp/city.bin")
studio = vao("/tmp/studio.bin")
W, H = (
    (960, 540)
    if os.getenv("DRAFT")
    else ((1280, 720) if os.getenv("MOVIE") else (1920, 1080))
)


def fb(w, h):
    return ctx.framebuffer(
        ctx.texture((w, h), 4, dtype="f2"), ctx.depth_renderbuffer((w, h))
    )


ref, out = fb(W // 2, H // 2), fb(W, H)
result = ctx.simple_framebuffer((W, H))


def norm(v):
    return v / np.linalg.norm(v)


def view(eye, y, z):
    back = norm(np.array(eye) - [0, y, z])
    right = norm(np.cross([0, 1, 0], back))
    up = np.cross(back, right)
    cam = np.eye(4)
    cam[:3, :3] = np.array([right, up, back]).T
    cam[:3, 3] = eye
    return cam


def render(num, eye, idx, focus=0.66, boost=0, burst=0, time=20, replay=None):
    obj = vao("/tmp/vehicle%d.bin" % num)
    aspect = W / H
    garage = 3 <= idx <= 8 or idx == 11
    chase = idx == 10
    k = np.tan((1.02 + 0.163 * boost + burst * 0.058) / 2) if chase else 0.36

    def get(flip):
        sign = -1 if flip else 1
        cam = view(np.array(eye) * [1, sign, 1], focus * sign, -3 if chase else 0)
        return cam, np.array(
            [
                [1 / aspect / k, 0, 0, 0],
                [0, sign / k, 0, 0],
                [0, 0, -1.001, -0.1],
                [0, 0, -1, 0],
            ]
        ) @ np.linalg.inv(cam)

    def setf(pr, flip=False):
        if replay is not None:
            data = replay[68:136] if flip else replay[:68]
            for i, key in enumerate(
                ["vp", "mirror", "camera", "env", "view", "fx", "car", "extra"]
            ):
                offset = 16 * i if i < 3 else 48 + 4 * (i - 3)
                if "f." + key in pr:
                    pr["f." + key].write(
                        data[offset : offset + (16 if i < 3 else 4)].tobytes()
                    )
            return
        cam, vp = get(flip)
        for key, val in dict(
            vp=vp,
            mirror=get(True)[1],
            camera=cam,
            env=(0.6, 0, 18, k) if garage else (0.74, 0.54, time, k),
            view=(aspect, 1 if flip else 0, burst, np.linalg.norm(eye)),
            fx=(boost, 0 if chase else 1, 0, 0),
            car=(0, 0, 0, 0),
            extra=(0, 0, 1, 0) if garage else (0, 1, 0, 0),
        ).items():
            if "f." + key in pr:
                pr["f." + key].write(np.array(val, "f4").T.copy().tobytes())

    # Restore the road texture after the previous frame used texture 0 for postprocessing.
    textures[0].use(0)
    for fbo, flip in [(ref, True), (out, False)]:
        fbo.use()
        fbo.clear()
        ctx.disable(gl.DEPTH_TEST)
        if not flip:
            ref.color_attachments[0].use(4)
        else:
            textures[0].use(4)
        setf(sky, flip)
        ctx.vertex_array(sky, []).render(vertices=3)
        ctx.enable(gl.DEPTH_TEST)
        setf(mat, flip)
        mat["model"].write(np.eye(4, dtype="f4").tobytes())
        (studio if garage else world).render()
        if replay is not None:
            mat["model"].write(replay[136:152].tobytes())
        obj.render()
        if replay is not None and replay[152] > 0:
            mat["model"].write(replay[153:169].tobytes())
            vao("/tmp/flames.bin").render()
            mat["model"].write(replay[136:152].tobytes())
        glazing = vao("/tmp/vehicle%d.bin" % num, True)
        if glazing:
            ctx.enable(gl.BLEND)
            ctx.blend_func = gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ZERO, gl.ONE
            fbo.depth_mask = False
            glazing.render()
            fbo.depth_mask = True
            ctx.disable(gl.BLEND)
    ctx.disable(gl.DEPTH_TEST)
    result.use()
    out.color_attachments[0].use(0)
    setf(finish)
    ctx.vertex_array(finish, []).render(vertices=3)
    im = Image.frombytes("RGB", (W, H), result.read(components=3)).transpose(
        Image.Transpose.FLIP_TOP_BOTTOM
    )
    if replay is not None:
        return im.tobytes()
    im.save("/tmp/preview%d.jpg" % idx, quality=95)
    im.resize((800, 450)).save("/tmp/small%d.jpg" % idx, quality=93)


if os.getenv("MOVIE"):
    proc = subprocess.Popen(
        [
            "ffmpeg",
            "-y",
            "-loglevel",
            "error",
            "-f",
            "rawvideo",
            "-pix_fmt",
            "rgb24",
            "-s",
            f"{W}x{H}",
            "-r",
            "30",
            "-i",
            "-",
            "-c:v",
            "libx264",
            "-preset",
            "fast",
            "-crf",
            "18",
            "-pix_fmt",
            "yuv420p",
            "-movflags",
            "+faststart",
            "/tmp/Nitro.mp4",
        ],
        stdin=subprocess.PIPE,
    )
    for frame in np.fromfile("/tmp/replay.bin", dtype="<f4").reshape(-1, 169):
        proc.stdin.write(render(0, [0, 2.45, 6.3], 10, replay=frame))
    proc.stdin.close()
    raise SystemExit(proc.wait())

for idx, (num, eye) in enumerate(
    [
        (0, [-4.02, 1.19, -4.81]),
        (0, [-4.45, 1.54, 4.52]),
        (0, [6.18, 1.27, 0.12]),
        (1, [-4.39, 1.43, -4.56]),
        (2, [4.6, 1.5, -4.5]),
        (3, [-4.27, 1.39, -5.1]),
        (4, [-4.41, 1.43, -4.66]),
        (5, [-5.07, 1.82, -6.12]),
        (6, [-4.94, 1.49, 4.27]),
        (0, [0.0, 1.17, -5.78]),
    ]
):
    render(num, eye, idx, 0.93 if num == 5 else 0.63)
render(0, [0, 2.45, 6.3], 10, 0.62, 1, 0.51, 18.19)
render(0, [-4.31, 1.39, -4.71], 11, 0.58)
