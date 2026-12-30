"""KayKit (CC0) yapılarını detaylandırır ve dünya eşyalarını üretir.

Her köşeye: renk * pişmiş ortam gölgesi (COLOR_0), döşeme UV'si (UV) ve desen sınıfı (UV2.x:
0 taş, 1 ahşap, 2 kiremit, 3 sıva, 4 düz). Üçgen sayısı değişmez; hepsi tek gölgelendiriciyle çizilir.

blender -b -P modeller.py -- <depo_koku>
"""
import colorsys
import math
import random
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = sys.argv[sys.argv.index("--") + 1]
OUT = ROOT + "/assets/dunya"
STONE, WOOD, TILE, PLASTER, PLAIN = range(5)
# Desenin bir tekrarının dünyadaki boyu (m)
PERIOD = {STONE: 2.2, WOOD: 1.5, TILE: 1.7, PLASTER: 3.0, PLAIN: 1.0}
random.seed(5)


def lin(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material():
    mat = bpy.data.materials.new("dunya")
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    node.layer_name = "Col"
    mat.node_tree.links.new(node.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    return mat


def occlusion(obj, scale, strength):
    """Her köşe-yüz için yarım küreye ışın atar; zemin de gölge yapar."""
    mesh = obj.data
    verts = [v.co.copy() for v in mesh.vertices]
    floor = min(v.z for v in verts)
    tree = BVHTree.FromPolygons(verts, [list(p.vertices) for p in mesh.polygons])
    reach = 1.6 / scale
    dirs = []
    for i in range(32):
        z = math.sqrt(1.0 - (i + 0.5) / 32)
        r = math.sqrt(1.0 - z * z)
        a = i * 2.39996
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    out = [1.0] * len(mesh.loops)
    for poly in mesh.polygons:
        n = poly.normal
        if n.length < 0.5:
            continue
        rot = n.to_track_quat("Z", "Y")
        for li in poly.loop_indices:
            v = verts[mesh.loops[li].vertex_index]
            start = v.lerp(poly.center, 0.15) + n * (0.04 / scale)
            hit = 0.0
            for d in dirs:
                ray = rot @ d
                _, _, _, dist = tree.ray_cast(start, ray, reach)
                if ray.z < -1e-4:
                    g = (floor - start.z) / ray.z
                    if 0 <= g < reach and (dist is None or g < dist):
                        dist = g
                if dist is not None:
                    hit += 1.0 - dist / reach * 0.6
            out[li] = 1.0 - strength * hit / len(dirs)
    return out


def finish(obj, name, scale, colors, classes, strength=0.75):
    """colors: her köşe-yüz için doğrusal renk, classes: her yüz için sınıf."""
    mesh = obj.data
    ao = occlusion(obj, scale, strength)
    while mesh.uv_layers:
        mesh.uv_layers.remove(mesh.uv_layers[0])
    while mesh.color_attributes:
        mesh.color_attributes.remove(mesh.color_attributes[0])
    mesh.uv_layers.new(name="UVMap")
    mesh.uv_layers.new(name="UV2")
    mesh.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    uv, uv2, col = mesh.uv_layers["UVMap"].data, mesh.uv_layers["UV2"].data, mesh.color_attributes["Col"].data
    for poly in mesh.polygons:
        n = poly.normal
        cls = classes[poly.index]
        t = Vector((0, 0, 1)).cross(n)
        t = t.normalized() if t.length > 0.05 else Vector((1, 0, 0))
        b = n.cross(t)
        k = scale / PERIOD[cls]
        for li in poly.loop_indices:
            p = mesh.vertices[mesh.loops[li].vertex_index].co
            uv[li].uv = (p.dot(t) * k, p.dot(b) * k)
            uv2[li].uv = (float(cls), 0.0)
            c = colors[li]
            a = ao[li]
            # gölgeler hafif morumsu: anime boyaması
            col[li].color = (c[0] * a ** 1.1, c[1] * a ** 1.15, c[2] * a ** 0.9, 1.0)
    mesh.materials.clear()
    mesh.materials.append(material())
    obj.name = name
    mesh.name = name
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath="%s/%s.glb" % (OUT, name), export_format="GLB", use_selection=True,
                              export_texcoords=True, export_normals=True, export_animations=False)


# ---------------------------------------------------------------- KayKit yapıları
def recolor(rgb, nz, house):
    h, s, v = colorsys.rgb_to_hsv(*rgb)
    blue = 0.48 < h < 0.72 and s > 0.35
    red = (h < 0.025 or h > 0.93) and s > 0.45
    if s < 0.24 and v > 0.3:
        if house and v > 0.72:
            return PLASTER, (min(1, v * 1.08), min(1, v * 1.01), v * 0.87)
        return STONE, (min(1, v * 1.02), v * 0.97, v * 0.89)
    if blue or red:
        c = colorsys.hsv_to_rgb(h, min(1, s * 1.05), min(1, v * 1.05))
        return (TILE if 0.12 < nz < 0.96 else PLAIN), c
    if 0.025 <= h < 0.14 and s > 0.22:
        if v > 0.88 and s < 0.42:
            return PLASTER, (min(1, v * 1.05), v * 0.97, v * 0.81)
        return WOOD, colorsys.hsv_to_rgb(h * 0.93, min(1, s * 1.05), v * 0.88)
    return PLAIN, (rgb[0] * 0.9, rgb[1] * 0.9, rgb[2] * 0.9)


def bake_model(name, scale, house=False, force=None):
    reset()
    bpy.ops.import_scene.gltf(filepath="%s/assets/kk/%s.glb" % (ROOT, name))
    obj = [o for o in bpy.data.objects if o.type == "MESH"][0]
    bpy.context.view_layer.update()
    world = obj.matrix_world.copy()
    obj.parent = None
    obj.data.transform(world)
    obj.matrix_world = Matrix.Identity(4)
    for o in list(bpy.data.objects):
        if o != obj:
            bpy.data.objects.remove(o)
    mesh = obj.data
    mesh.update()
    image = None
    for mat in mesh.materials:
        for node in mat.node_tree.nodes:
            if node.type == "TEX_IMAGE":
                image = node.image
    pixels = list(image.pixels) if image else None
    old = mesh.color_attributes[0] if mesh.color_attributes else None
    colors = [None] * len(mesh.loops)
    classes = []
    for poly in mesh.polygons:
        raw = []
        for li in poly.loop_indices:
            if pixels:
                u = mesh.uv_layers.active.data[li].uv
                w, h = image.size
                i = (int((u.y % 1.0) * h) % h * w + int((u.x % 1.0) * w) % w) * 4
                raw.append(tuple(pixels[i:i + 3]))
            else:
                ix = li if old.domain == "CORNER" else mesh.loops[li].vertex_index
                c = old.data[ix].color
                raw.append(tuple(max(0.0, x) ** (1 / 2.2) for x in c[:3]))
        avg = tuple(sum(c[i] for c in raw) / len(raw) for i in range(3))
        cls = force if force is not None else recolor(avg, poly.normal.z, house)[0]
        classes.append(cls)
        for li, c in zip(poly.loop_indices, raw):
            colors[li] = lin(recolor(c, poly.normal.z, house)[1] if force is None else c)
    finish(obj, name, scale, colors, classes, 0.4 if force == STONE else 0.55)


# ---------------------------------------------------------------- yeni eşyalar
class Kit:
    """Godot eksenlerinde (x sağ, y yukarı, z ön) parça toplar."""

    def __init__(self):
        self.verts, self.faces, self.colors, self.classes = [], [], [], []

    def face(self, pts, color, cls):
        start = len(self.verts)
        self.verts += [Vector((p[0], -p[2], p[1])) for p in pts]
        self.faces.append(list(range(start, start + len(pts))))
        shade = random.uniform(0.9, 1.08)
        self.colors += [lin(tuple(min(1.0, c * shade) for c in color))] * len(pts)
        self.classes.append(cls)

    def box(self, at, size, color, cls, yaw=0.0, pitch=0.0, roll=0.0, bottom=False):
        m = Matrix.Rotation(yaw, 3, "Y") @ Matrix.Rotation(pitch, 3, "X") @ Matrix.Rotation(roll, 3, "Z")
        h = [s * 0.5 for s in size]
        c = [Vector(at) + m @ Vector((x * h[0], y * h[1], z * h[2])) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
        quads = [(4, 6, 7, 5), (0, 1, 3, 2), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4)]
        if bottom:
            quads.append((0, 4, 5, 1))
        for q in quads:
            self.face([c[i] for i in q], color, cls)

    def tube(self, at, r0, r1, height, color, cls, sides=7, axis="y", yaw=0.0, cap=True):
        def put(x, y, z):
            v = Vector((x, y, z))
            if axis == "x":
                v = Vector((y, -x, z))
            return Vector(at) + Matrix.Rotation(yaw, 3, "Y") @ v
        ring = [(math.cos(-math.tau * i / sides), math.sin(-math.tau * i / sides)) for i in range(sides)]
        low = [put(x * r0, 0, z * r0) for x, z in ring]
        high = [put(x * r1, height, z * r1) for x, z in ring]
        for i in range(sides):
            j = (i + 1) % sides
            if r1 > 0.001:
                self.face([low[i], low[j], high[j], high[i]], color, cls)
            else:
                self.face([low[i], low[j], put(0, height, 0)], color, cls)
        if cap and r1 > 0.001:
            self.face(high, color, cls)
            if axis == "x":
                self.face(low[::-1], color, cls)

    def rock(self, at, size, color):
        t = (1 + 5 ** 0.5) / 2
        base = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
                (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
        pts = []
        for p in base:
            v = Vector(p).normalized() * random.uniform(0.75, 1.15)
            pts.append(Vector(at) + Vector((v.x * size[0], v.y * size[1], v.z * size[2])))
        for f in [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
                  (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11),
                  (6, 2, 10), (8, 6, 7), (9, 8, 1)]:
            self.face([pts[i] for i in f], color, STONE)

    def blade(self, at, length, width, yaw, lean, color):
        """İki yüzlü sivri yaprak."""
        d = Vector((math.cos(yaw), 0, math.sin(yaw)))
        side = Vector((-d.z, 0, d.x)) * width * 0.5
        o = Vector(at)
        mid = o + d * length * lean * 0.45 + Vector((0, length * 0.65, 0))
        tip = o + d * length * lean + Vector((0, length * (1.0 - lean * 0.45), 0))
        for pts in ([o, mid + side, tip, mid - side], [o, mid - side, tip, mid + side]):
            self.face(pts, color, PLAIN)

    def flower(self, at, color, r=0.07):
        o = Vector(at)
        stem = o + Vector((0, -o.y, 0))
        for k in (0.0, math.pi / 2):
            w = Vector((math.cos(k), 0, math.sin(k))) * 0.012
            for pts in ([stem - w, stem + w, o], [stem + w, stem - w, o]):
                self.face(pts, (0.25, 0.5, 0.18), PLAIN)
        ring = [o + Vector((math.cos(-math.tau * i / 5) * r, 0.025, math.sin(-math.tau * i / 5) * r)) for i in range(5)]
        for i in range(5):
            self.face([o, ring[i], ring[(i + 1) % 5]], color, PLAIN)

    def export(self, name, strength=0.55):
        reset()
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        finish(obj, name, 1.0, self.colors, self.classes, strength)


WOOD_C, WOOD_D, HAY = (0.58, 0.39, 0.23), (0.40, 0.27, 0.17), (0.86, 0.70, 0.30)
ROCK_C, IRON, CLOTH = (0.62, 0.59, 0.55), (0.27, 0.27, 0.32), (0.80, 0.72, 0.56)
LEAF = [(0.30, 0.55, 0.22), (0.42, 0.62, 0.22), (0.22, 0.47, 0.26)]
PETALS = [(0.98, 0.95, 0.88), (0.98, 0.80, 0.22), (0.93, 0.45, 0.55), (0.45, 0.58, 0.95), (0.85, 0.25, 0.22)]


def cicek():
    k = Kit()
    main, other = random.sample(PETALS, 2)
    for i in range(7):
        a, r = random.uniform(0, math.tau), random.uniform(0.05, 0.75)
        k.flower((math.cos(a) * r, random.uniform(0.2, 0.42), math.sin(a) * r), main if i < 5 else other, random.uniform(0.06, 0.09))
    for i in range(9):
        a, r = random.uniform(0, math.tau), random.uniform(0.0, 0.7)
        k.blade((math.cos(a) * r, 0, math.sin(a) * r), random.uniform(0.2, 0.38), 0.07, random.uniform(0, math.tau), 0.5, random.choice(LEAF))
    k.export("cicek", 0.3)


def tas_ot():
    k = Kit()
    k.rock((0, 0.16, 0), (0.45, 0.3, 0.38), ROCK_C)
    k.rock((0.5, 0.07, 0.2), (0.2, 0.14, 0.2), ROCK_C)
    k.rock((-0.35, 0.05, 0.42), (0.13, 0.09, 0.14), ROCK_C)
    for i in range(14):
        a = random.uniform(0, math.tau)
        c = Vector((-0.5, 0, -0.25)) if i < 9 else Vector((0.45, 0, -0.35))
        k.blade(c + Vector((math.cos(a) * 0.12, 0, math.sin(a) * 0.12)), random.uniform(0.4, 0.75), 0.17, a, 0.6, random.choice(LEAF))
    for x, z, s in ((0.28, 0.52, 1.0), (0.42, 0.62, 0.65)):
        k.tube((x, 0, z), 0.035 * s, 0.03 * s, 0.16 * s, (0.94, 0.90, 0.80), PLAIN, 5, cap=False)
        k.tube((x, 0.14 * s, z), 0.12 * s, 0.0, 0.11 * s, (0.82, 0.27, 0.20), PLAIN, 6)
    k.export("tas_ot", 0.6)


def yol_tasi():
    """Yol kenarı: taş yığını, fenerli direk ve bez."""
    k = Kit()
    for y, s in ((0.18, 0.42), (0.46, 0.3), (0.68, 0.2)):
        k.rock((-0.45, y, 0.1), (s, s * 0.6, s), ROCK_C)
    k.box((0.2, 0.95, 0), (0.14, 1.9, 0.14), WOOD_D, WOOD)
    k.box((0.42, 1.82, 0), (0.58, 0.09, 0.09), WOOD_D, WOOD)
    k.box((0.64, 1.62, 0), (0.2, 0.26, 0.2), (1.0, 0.82, 0.42), PLAIN, bottom=True)
    k.tube((0.64, 1.75, 0), 0.19, 0.0, 0.13, IRON, PLAIN, 4)
    for side in (0.072, -0.072):
        pts = [(0.14, 1.55, side), (0.26, 1.55, side), (0.24, 1.02, side * 2.2), (0.19, 1.14, side * 1.9), (0.14, 1.0, side * 2.2)]
        for p in (pts, pts[::-1]):
            k.face(p, (0.22, 0.45, 0.72), PLAIN)
    k.rock((0.2, 0.05, 0.05), (0.3, 0.16, 0.3), ROCK_C)
    k.export("yol_tasi")


def hay(k, x, z, yaw):
    k.tube((x, 0.45, z), 0.45, 0.45, 0.9, HAY, PLAIN, 9, axis="x", yaw=yaw)


def woodpile(k, x, z, yaw):
    m = Matrix.Rotation(yaw, 3, "Y")
    for row, n in enumerate((5, 4, 3)):
        for i in range(n):
            p = m @ Vector((-0.45, 0.14 + row * 0.23, (i - (n - 1) / 2) * 0.27))
            k.tube((x + p.x, p.y, z + p.z), 0.13, 0.13, 0.9, WOOD_C, WOOD, 6, axis="x", yaw=yaw)


def barrel(k, x, z):
    k.tube((x, 0, z), 0.3, 0.38, 0.4, WOOD_C, WOOD, 8, cap=False)
    k.tube((x, 0.4, z), 0.38, 0.3, 0.4, WOOD_C, WOOD, 8)
    for y in (0.16, 0.6):
        k.tube((x, y, z), 0.362, 0.372, 0.07, IRON, PLAIN, 8, cap=False)


def crate(k, x, z, s, yaw, y=0.0):
    k.box((x, y + s / 2, z), (s, s, s), WOOD_C, WOOD, yaw)
    k.box((x, y + s + 0.02, z), (s * 1.08, 0.06, s * 1.08), WOOD_D, WOOD, yaw)


def cart(k, x, z, yaw):
    m = Matrix.Rotation(yaw, 3, "Y")

    def at(lx, ly, lz):
        p = m @ Vector((lx, ly, lz))
        return (x + p.x, p.y, z + p.z)
    k.box(at(0, 0.7, 0), (2.0, 0.14, 1.1), WOOD_C, WOOD, yaw, bottom=True)
    for s in (-0.55, 0.55):
        k.box(at(0, 0.98, s), (2.0, 0.34, 0.09), WOOD_D, WOOD, yaw, bottom=True)
        k.box(at(1.45, 0.55, s * 0.6), (1.2, 0.09, 0.09), WOOD_D, WOOD, yaw, roll=-0.38, bottom=True)
        # tekerlek: çember ve parmaklar
        for i in range(8):
            a = math.tau * i / 8
            k.box(at(-0.25 + math.cos(a) * 0.46, 0.5 + math.sin(a) * 0.46, s * 1.25), (0.38, 0.1, 0.1), WOOD_D, WOOD, yaw, roll=a + math.pi / 2, bottom=True)
        for i in range(3):
            k.box(at(-0.25, 0.5, s * 1.25), (0.9, 0.06, 0.06), WOOD_C, WOOD, yaw, roll=math.pi * i / 3, bottom=True)
    for lx, lz, s in ((-0.55, 0.0, 0.5), (0.05, 0.12, 0.42), (0.55, -0.1, 0.36)):
        k.rock(at(lx, 0.95, lz), (s, s * 0.7, s), HAY)


def rail(k, a, b):
    """Kazıklı ahşap çit."""
    a, b = Vector((a[0], 0, a[1])), Vector((b[0], 0, b[1]))
    n = max(1, int((b - a).length / 1.6))
    yaw = math.atan2(-(b - a).z, (b - a).x)
    for i in range(n + 1):
        p = a.lerp(b, i / n)
        k.box((p.x, 0.48, p.z), (0.13, 0.96, 0.13), WOOD_D, WOOD, yaw)
    mid = (a + b) / 2
    for y in (0.4, 0.75):
        k.box((mid.x, y, mid.z), ((b - a).length, 0.09, 0.06), WOOD_C, WOOD, yaw, bottom=True)


def bed(k, x, z, length, yaw):
    """Ev dibinde çiçek tarhı."""
    m = Matrix.Rotation(yaw, 3, "Y")
    k.box((x, 0.1, z), (length, 0.2, 0.55), (0.45, 0.31, 0.2), WOOD, yaw)
    for i in range(int(length * 5)):
        p = m @ Vector((-length / 2 + 0.12 + i * 0.2, 0, random.uniform(-0.15, 0.15)))
        k.blade((x + p.x, 0.18, z + p.z), 0.28, 0.14, random.uniform(0, math.tau), 0.55, random.choice(LEAF))
        if i % 2 == 0:
            k.flower((x + p.x, random.uniform(0.42, 0.55), z + p.z), random.choice(PETALS), 0.08)


def bench(k, x, z, yaw):
    m = Matrix.Rotation(yaw, 3, "Y")
    k.box((x, 0.42, z), (1.5, 0.1, 0.42), WOOD_C, WOOD, yaw, bottom=True)
    for s in (-0.6, 0.6):
        p = m @ Vector((s, 0, 0))
        k.box((x + p.x, 0.19, z + p.z), (0.12, 0.38, 0.36), WOOD_D, WOOD, yaw)


def koy_esya():
    """Köy meydanının çevresi; konumlar village.gd yerleşimine göre."""
    k = Kit()
    cart(k, -20.5, 3.5, 1.1)
    hay(k, -19.0, 7.2, 0.3)
    hay(k, -19.8, 8.3, 0.1)
    woodpile(k, -9.5, -9.0, 0.4)
    barrel(k, -8.3, -8.2)
    barrel(k, -10.4, 16.0)
    crate(k, -9.4, 16.4, 0.7, 0.3)
    crate(k, -9.5, 16.5, 0.45, 0.8, 0.74)
    hay(k, 21.0, 12.0, 1.7)
    hay(k, 21.3, 10.8, 1.5)
    hay(k, 21.2, 11.4, 1.6)
    woodpile(k, 18.0, -13.0, -0.7)
    cart(k, 5.0, -20.0, -0.25)
    for x, z, ln, yaw in ((-15.0, -0.8, 2.6, 0.0), (13.0, -6.6, 2.6, -0.7), (-4.0, -13.9, 2.4, 0.0), (-12.4, 17.6, 2.4, 2.4)):
        bed(k, x, z, ln, yaw)
    bench(k, -2.2, 6.8, -0.9)
    bench(k, -12.0, -1.5, 0.6)
    for a, b in (((-22, -14), (-12, -23)), ((8, -21), (18, -17)), ((24, 3), (23, 15)), ((-21, 11), (-19, 20)), ((-19, 20), (-10, 23))):
        rail(k, a, b)
    k.export("koy_esya")


def tent(k, x, z, yaw):
    m = Matrix.Rotation(yaw, 3, "Y")

    def at(lx, ly, lz):
        return Vector((x, 0, z)) + m @ Vector((lx, ly, lz))
    a, b, t = at(-1.3, 0, 1.5), at(1.3, 0, 1.5), at(0, 1.9, 1.5)
    c, d, u = at(-1.3, 0, -1.5), at(1.3, 0, -1.5), at(0, 1.9, -1.5)
    k.face([a, t, u, c], CLOTH, PLASTER)
    k.face([t, b, d, u], CLOTH, PLASTER)
    k.face([d, c, u], CLOTH, PLASTER)
    k.face([a, at(-0.35, 0, 1.5), t], (0.55, 0.35, 0.22), PLAIN)
    k.face([at(0.35, 0, 1.5), b, t], (0.55, 0.35, 0.22), PLAIN)
    k.box(at(0, 1.0, 1.55), (0.1, 2.1, 0.1), WOOD_D, WOOD, yaw)


def rack(k, x, z, yaw):
    m = Matrix.Rotation(yaw, 3, "Y")
    k.box((x, 0.95, z), (1.8, 0.1, 0.1), WOOD_D, WOOD, yaw, bottom=True)
    for i in range(5):
        p = m @ Vector((-0.7 + i * 0.35, 0, 0.12))
        k.box((x + p.x, 0.85, z + p.z), (0.06, 1.7, 0.06), WOOD_C, WOOD, yaw, pitch=-0.12)
        k.tube((x + p.x, 1.66, z + p.z - 0.1), 0.08, 0.0, 0.3, (0.7, 0.72, 0.78), PLAIN, 4)
    for s in (-0.9, 0.9):
        p = m @ Vector((s, 0, 0))
        k.box((x + p.x, 0.55, z + p.z), (0.12, 1.1, 0.12), WOOD_D, WOOD, yaw)


def kale_avlu():
    """Sur içi: +z kapıya bakar. Ortadaki yol boş kalır."""
    k = Kit()
    tent(k, -11.0, 4.0, 1.3)
    tent(k, -11.5, -3.0, 1.9)
    rack(k, 12.0, 4.0, -1.35)
    rack(k, 12.4, 0.5, -1.57)
    for x, z in ((11.5, -5.0), (12.3, -4.2), (11.4, -3.7), (-9.0, 9.5)):
        barrel(k, x, z)
    crate(k, 10.0, 8.5, 0.9, 0.2)
    crate(k, 10.9, 8.0, 0.6, 0.7)
    crate(k, 10.0, 8.5, 0.55, 0.9, 0.94)
    hay(k, 8.0, 11.0, 0.6)
    hay(k, -6.5, 11.8, -0.5)
    woodpile(k, -8.5, -9.0, 0.7)
    cart(k, 9.0, -9.0, 2.3)
    for x, z in ((-5.0, 2.0), (5.5, -3.0)):
        for i in range(7):
            a = math.tau * i / 7
            k.rock((x + math.cos(a) * 0.55, 0.1, z + math.sin(a) * 0.55), (0.2, 0.14, 0.2), ROCK_C)
        for i in range(3):
            k.box((x, 0.14, z), (0.85, 0.14, 0.14), WOOD_D, WOOD, math.pi * i / 3, bottom=True)
        k.tube((x, 0.15, z), 0.26, 0.0, 0.75, (1.0, 0.55, 0.12), PLAIN, 6)
        k.tube((x + 0.08, 0.15, z + 0.05), 0.15, 0.0, 0.5, (1.0, 0.85, 0.3), PLAIN, 5)
    k.export("kale_avlu")


def kapi():
    """Kapı önü: meşaleli taş kaideler (yerel x = sur boyunca, +z dışarı)."""
    k = Kit()
    for s in (-1, 1):
        x = s * 3.1
        k.box((x, 0.35, 1.8), (0.9, 0.7, 0.9), ROCK_C, STONE)
        k.box((x, 1.2, 1.8), (0.6, 1.0, 0.6), ROCK_C, STONE)
        k.box((x, 1.8, 1.8), (0.85, 0.2, 0.85), ROCK_C, STONE, bottom=True)
        k.tube((x, 1.9, 1.8), 0.2, 0.42, 0.34, IRON, PLAIN, 7)
        k.tube((x, 2.22, 1.8), 0.28, 0.0, 0.8, (1.0, 0.55, 0.12), PLAIN, 6)
        k.tube((x, 2.24, 1.86), 0.16, 0.0, 0.52, (1.0, 0.86, 0.32), PLAIN, 5)
        # sivri kazık barikat
        for i in range(5):
            px = s * (4.3 + i * 0.42)
            k.box((px, 0.55, 1.5), (0.16, 1.3, 0.16), WOOD_C, WOOD, pitch=0.5)
        k.box((s * 5.15, 0.45, 1.5), (2.2, 0.12, 0.12), WOOD_D, WOOD)
    k.export("kapi")


def tarla():
    """Sürülmüş tarla: alçak taban ve dört toprak sırtı."""
    k = Kit()
    k.box((0, 0.05, 0), (3.2, 0.1, 3.2), (0.36, 0.24, 0.15), PLASTER)
    for i in range(4):
        x = -1.15 + i * 0.77
        a, b, c = (x - 0.3, 0.1), (x, 0.22), (x + 0.3, 0.1)
        for p, q in ((a, b), (b, c)):
            k.face([(p[0], p[1], 1.5), (q[0], q[1], 1.5), (q[0], q[1], -1.5), (p[0], p[1], -1.5)], (0.52, 0.36, 0.22), PLASTER)
        for z, order in ((1.5, (a, c, b)), (-1.5, (a, b, c))):
            k.face([(p[0], p[1], z) for p in order], (0.44, 0.3, 0.19), PLASTER)
    k.export("tarla", 0.4)


for args in (("kale", 4.0), ("kale_al", 4.2), ("kule", 4.6), ("kule_gok", 4.6), ("sur", 3.4), ("kuyu", 2.8),
             ("cit", 1.9), ("fici", 4.0), ("sandik", 4.0), ("cuval", 7.0), ("hazine", 4.0)):
    bake_model(*args)
for args in (("ev_a", 5.5), ("ev_b", 5.0), ("degirmen", 6.5), ("pazar", 3.0)):
    bake_model(*args, house=True)
bake_model("kaya", 5.0, force=STONE)
bake_model("kaya_sutun", 1.0, force=STONE)
for make in (tarla, cicek, tas_ot, yol_tasi, koy_esya, kale_avlu, kapi):
    make()
print("BITTI")
