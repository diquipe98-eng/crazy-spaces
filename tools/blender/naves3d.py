"""Naves modulares 3D de Crazy Space's, renderizadas por piezas a sprites HD.

Uso (Blender sin interfaz; ruta absoluta del script):
  flatpak run --filesystem=/media/diego/COSAS org.blender.Blender -b --factory-startup \
      -P <godot>/tools/blender/naves3d.py -- [--solo drift,comet] [--res 4] [--prueba]

Marco común de TODAS las piezas (así se combinan entre plantillas):
  - la nave apunta a +Y; 1 unidad de Blender = 10 unidades del juego
  - lienzo de 9.6 x 9.6 (96 del juego, como Ensamblador.LADO) centrado en el origen
  - anclajes: casco y=-1.9..+2.1 (semiancho <= 0.75) · arma desde y=+1.9 hacia delante
              alas con la raíz en |x|=0.5, y=-1.3..+0.9 · motor desde y=-1.3 hacia atrás
Cada pieza se renderiza sola (cámara ortográfica cenital, fondo transparente, luz
principal arriba a la izquierda como el resto del juego) y se le pone un contorno
oscuro para que se lea sobre el fondo. Sale a art/piezas/<plantilla>_<ranura>.png.
Con --prueba, además, la nave entera a tools/blender/salida/<plantilla>.png.
"""
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector

RAIZ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))   # godot/
SALIDA = os.path.join(RAIZ, "art", "piezas")
PRUEBAS = os.path.join(RAIZ, "tools", "blender", "salida")
LADO = 9.6

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
def arg(nombre, defecto):
    if nombre in args:
        i = args.index(nombre)
        return args[i + 1] if i + 1 < len(args) and not args[i + 1].startswith("--") else True
    return defecto
RES = int(arg("--res", 2))          # píxeles por unidad del juego (2 -> lienzo de 192 px; en pantalla ~1:1 a 1280x720)
SOLO = arg("--solo", "")
PRUEBA = bool(arg("--prueba", False))
TIRA = None
CONTORNO = max(1, round(RES * 0.75))  # px de contorno (~1 px en pantalla)

# ---------------------------------------------------------------- escena
def limpiar():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = int(96 * RES)
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    try:
        sc.eevee.taa_render_samples = 32
        sc.eevee.use_raytracing = True      # oclusión y reflejos entre piezas
        sc.eevee.use_fast_gi = True
        sc.eevee.use_shadows = True
    except Exception:
        pass
    w = bpy.data.worlds.new("mundo")
    sc.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.08, 0.1, 0.2, 1)   # ambiente azulado del espacio
    bg.inputs[1].default_value = 0.8
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = LADO
    co = bpy.data.objects.new("cam", cam)
    co.location = (0, 0, 20)
    sc.collection.objects.link(co)
    sc.camera = co
    for nombre, energia, rot, color in [
        ("clave", 4.5, (math.radians(40), math.radians(-32), math.radians(-35)), (1.0, 0.97, 0.92)),
        ("relleno", 1.3, (math.radians(-45), math.radians(38), 0), (0.5, 0.65, 1.0)),
        ("contra", 2.5, (math.radians(-72), 0, math.radians(180)), (1.0, 0.55, 0.4)),
    ]:
        l = bpy.data.lights.new(nombre, "SUN")
        l.energy = energia
        l.color = color
        o = bpy.data.objects.new(nombre, l)
        o.rotation_euler = rot
        sc.collection.objects.link(o)

# ---------------------------------------------------------------- materiales
def hexa(h):
    h = h.lstrip("#")
    return tuple((int(h[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4))   # sRGB -> lineal

def mat(nombre, color, metal=0.6, rugoso=0.35, emision=None, fuerza=0.0, paneles=False):
    m = bpy.data.materials.get(nombre)
    if m:
        return m
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    nt = m.node_tree
    p = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Metallic"].default_value = metal
    p.inputs["Roughness"].default_value = rugoso
    if emision:
        for clave in ("Emission Color", "Emission"):
            if clave in p.inputs:
                p.inputs[clave].default_value = (*emision, 1)
                break
        p.inputs["Emission Strength"].default_value = fuerza
    if paneles:
        # líneas de panel: ladrillos en coordenadas del objeto, juntas oscuras
        tc = nt.nodes.new("ShaderNodeTexCoord")
        br = nt.nodes.new("ShaderNodeTexBrick")
        br.inputs["Scale"].default_value = 1.3
        br.inputs["Mortar Size"].default_value = 0.012
        br.inputs["Brick Width"].default_value = 1.1
        br.inputs["Row Height"].default_value = 0.5
        br.inputs["Color1"].default_value = (*color, 1)
        br.inputs["Color2"].default_value = (*[c * 0.92 for c in color], 1)
        br.inputs["Mortar"].default_value = (*[c * 0.4 for c in color], 1)
        nt.links.new(tc.outputs["Object"], br.inputs["Vector"])
        nt.links.new(br.outputs["Color"], p.inputs["Base Color"])
    return m

# ---------------------------------------------------------------- geometría
def objeto(nombre, bm, materiales, bisel=0.03, suave=True):
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(nombre, me)
    bpy.context.scene.collection.objects.link(o)
    for m in materiales:
        me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = suave
    if bisel > 0:
        b = o.modifiers.new("bisel", "BEVEL")
        b.width = bisel
        b.segments = 2
        b.limit_method = "ANGLE"
    return o

def loft(secciones, n=16, expo=2.5):
    """Sólido por secciones (y, semiancho, semialto, z_centro) con forma de superelipse."""
    bm = bmesh.new()
    anillos = []
    for (y, w, h, z) in secciones:
        anillo = []
        for i in range(n):
            a = i / n * math.tau
            c, s = math.cos(a), math.sin(a)
            x = math.copysign(abs(c) ** (2 / expo), c) * max(w, 0.005)
            zz = math.copysign(abs(s) ** (2 / expo), s) * max(h, 0.005) + z
            anillo.append(bm.verts.new((x, y, zz)))
        anillos.append(anillo)
    for a, b in zip(anillos, anillos[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bm.faces.new(list(reversed(anillos[0])))
    bm.faces.new(anillos[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm

def placa(contorno, g_raiz, g_punta, z=0.0, eje_x=0.0):
    """Polígono en XY extruido; más delgado cuanto más lejos de eje_x."""
    bm = bmesh.new()
    lejos = max(abs(x - eje_x) for x, _ in contorno) or 1
    arriba, abajo = [], []
    for (x, y) in contorno:
        t = abs(x - eje_x) / lejos
        g = g_raiz + (g_punta - g_raiz) * t
        arriba.append(bm.verts.new((x, y, z + g / 2)))
        abajo.append(bm.verts.new((x, y, z - g / 2)))
    n = len(contorno)
    bm.faces.new(arriba)
    bm.faces.new(list(reversed(abajo)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((arriba[i], abajo[i], abajo[j], arriba[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm

def espejo(o):
    m = o.modifiers.new("espejo", "MIRROR")
    m.use_axis[0] = True
    o.modifiers.move(len(o.modifiers) - 1, 0)
    return o

def caja(c, s, material, bisel=0.02):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * s[0] + c[0], v.co.y * s[1] + c[1], v.co.z * s[2] + c[2]))
    return objeto("caja", bm, [material], bisel, suave=False)

def tubo(x, y0, y1, r, material, z=0.0, n=14, puntas=(1.0, 1.0)):
    """Cilindro a lo largo de Y de y0 a y1 (los extremos pueden estrecharse)."""
    secs = [(y0, r * puntas[0], r * puntas[0], z), (y0 + (y1 - y0) * 0.15, r, r, z),
            (y1 - (y1 - y0) * 0.15, r, r, z), (y1, r * puntas[1], r * puntas[1], z)]
    o = objeto("tubo", loft(secs, n=n, expo=2.0), [material], 0.01)
    o.location.x = x
    return o

def par(f, *a, **k):
    """Llama f(lado, ...) para los dos lados y junta las piezas."""
    out = []
    for lado in (-1, 1):
        r = f(lado, *a, **k)
        out += r if isinstance(r, list) else [r]
    return out

# ---------------------------------------------------------------- plantillas
# Cada plantilla da forma a sus 4 piezas (unidades de Blender; x10 = juego).
# pintura = color propio (NAVES.color, más profundo), blanco = placas claras, luz = luces/motores.
# alas.contorno: media ala (x >= 0.5), desde la raíz delantera por el borde de ataque
# hasta la punta (índice "punta") y de vuelta por el borde de salida a la raíz trasera.
PLANTILLAS = {
    "drift": {"pintura": "2f8fe0", "blanco": "e6eef8", "luz": "45c8ff",
        "casco": {"ancho": 0.62, "alto": 0.45, "cabina": 0.55, "tomas": True},
        "alas": {"contorno": [(0.5, 0.7), (1.6, -0.2), (3.0, -0.85), (3.0, -1.55), (1.9, -1.45), (0.5, -1.2)], "punta": 2, "pods": (0.11, -1.9, -0.5)},
        "motor": {"n": 2, "sep": 0.42, "radio": 0.25, "largo": 1.9},
        "arma": {"largo": 1.6, "canones": 2, "sep": 0.32}},
    "comet": {"pintura": "d9482a", "blanco": "f4ece0", "luz": "ffb45a",
        "casco": {"ancho": 0.46, "alto": 0.4, "cabina": 0.7, "tomas": False},
        "alas": {"contorno": [(0.5, 0.3), (1.3, -0.6), (2.0, -1.25), (2.0, -1.65), (1.2, -1.5), (0.5, -1.3)], "punta": 2, "aletas": True},
        "motor": {"n": 2, "sep": 0.3, "radio": 0.2, "largo": 1.8},
        "arma": {"largo": 2.0, "canones": 1, "sep": 0.0}},
    "spectra": {"pintura": "7a3fd0", "blanco": "e8e0f8", "luz": "d08cff",
        "casco": {"ancho": 0.7, "alto": 0.5, "cabina": 0.35, "tomas": True},
        "alas": {"contorno": [(0.5, 0.9), (1.5, 0.8), (2.6, 0.4), (3.4, -0.2), (3.2, -0.9), (2.7, -0.7), (2.4, -1.2), (1.9, -0.95), (1.5, -1.4), (0.5, -1.2)], "punta": 3},
        "motor": {"n": 2, "sep": 0.4, "radio": 0.24, "largo": 1.7},
        "arma": {"largo": 1.3, "canones": 2, "sep": 0.22}},
    "vortex": {"pintura": "1f9f8e", "blanco": "dcf4ee", "luz": "7dffe0",
        "casco": {"ancho": 0.66, "alto": 0.5, "cabina": 0.3, "tomas": True},
        "alas": {"contorno": [(0.5, 0.4), (1.2, 0.9), (1.55, 1.9), (1.8, 2.75), (2.15, 2.5), (2.05, 1.4), (1.85, 0.3), (1.6, -0.9), (0.5, -1.2)], "punta": 3},
        "motor": {"n": 2, "sep": 0.38, "radio": 0.25, "largo": 1.6},
        "arma": {"largo": 1.2, "canones": 1, "sep": 0.0}},
    "manta": {"pintura": "1590a8", "blanco": "d8f2f6", "luz": "6af2ff",
        "casco": {"ancho": 0.72, "alto": 0.45, "cabina": 0.6, "tomas": False},
        "alas": {"contorno": [(0.5, 1.4), (1.8, 0.4), (3.4, -0.6), (3.3, -1.05), (2.2, -1.35), (0.5, -1.45)], "punta": 2},
        "motor": {"n": 2, "sep": 0.42, "radio": 0.26, "largo": 1.6},
        "arma": {"largo": 1.5, "canones": 2, "sep": 0.42}},
    "bastion": {"pintura": "c08a2a", "blanco": "f4ead0", "luz": "ffd060",
        "casco": {"ancho": 0.75, "alto": 0.6, "cabina": 0.4, "tomas": True},
        "alas": {"contorno": [(0.5, 0.6), (1.4, 0.55), (1.4, -1.2), (0.5, -1.3)], "punta": 1, "pods": (0.42, -1.9, 1.2)},
        "motor": {"n": 3, "sep": 0.36, "radio": 0.25, "largo": 1.5},
        "arma": {"largo": 1.3, "canones": 3, "sep": 0.25}},
    "wraith": {"pintura": "6f6aa8", "blanco": "eceaf6", "luz": "c8a8ff",
        "casco": {"ancho": 0.58, "alto": 0.45, "cabina": 0.5, "tomas": True},
        "alas": {"contorno": [(0.5, 0.2), (1.6, 0.6), (2.7, 1.55), (2.95, 1.3), (2.4, 0.2), (2.6, -1.0), (1.5, -1.15), (0.5, -1.3)], "punta": 2},
        "motor": {"n": 2, "sep": 0.42, "radio": 0.24, "largo": 1.8},
        "arma": {"largo": 1.7, "canones": 2, "sep": 0.28}},
    "phoenix": {"pintura": "e04a2a", "blanco": "ffe2c0", "luz": "ffb040",
        "casco": {"ancho": 0.6, "alto": 0.48, "cabina": 0.45, "tomas": False},
        "alas": {"contorno": [(0.5, 0.6), (1.4, 0.4), (2.6, 1.0), (3.2, 1.6), (2.9, 0.5), (3.4, 0.0), (2.8, -0.4), (3.1, -1.0), (2.2, -0.9), (1.4, -1.4), (0.5, -1.2)], "punta": 3},
        "motor": {"n": 1, "sep": 0.0, "radio": 0.32, "largo": 1.7},
        "arma": {"largo": 1.6, "canones": 2, "sep": 0.2}},
    "leviathan": {"pintura": "3a6ea8", "blanco": "d8e2ee", "luz": "8fd0ff",
        "casco": {"ancho": 0.74, "alto": 0.55, "cabina": 0.5, "tomas": True},
        "alas": {"contorno": [(0.5, 0.5), (1.9, -0.1), (2.6, -0.6), (2.6, -1.5), (1.5, -1.65), (0.5, -1.45)], "punta": 2, "pods": (0.13, -1.8, -0.3)},
        "motor": {"n": 4, "sep": 0.3, "radio": 0.21, "largo": 1.6},
        "arma": {"largo": 1.4, "canones": 2, "sep": 0.36}},
    "eclipse": {"pintura": "b02ab0", "blanco": "f0d8f0", "luz": "ff7af0",
        "casco": {"ancho": 0.68, "alto": 0.5, "cabina": 0.4, "tomas": True},
        "alas": {"contorno": [(0.5, 0.3), (1.6, 0.0), (2.6, 0.5), (3.15, 1.4), (3.05, 2.1), (3.45, 1.2), (3.35, 0.0), (2.75, -1.0), (1.6, -1.3), (0.5, -1.3)], "punta": 4},
        "motor": {"n": 2, "sep": 0.44, "radio": 0.26, "largo": 1.7},
        "arma": {"largo": 1.5, "canones": 3, "sep": 0.24}},
}

def construir_casco(p, pin, bla, osc, vid):
    w, h = p["ancho"], p["alto"]
    secs = [(-1.9, w * 0.7, h * 0.55, 0.0), (-1.5, w * 0.95, h * 0.85, 0.04), (-0.4, w * 1.08, h, 0.08),
            (0.9, w, h * 0.95, 0.08), (1.7, w * 0.72, h * 0.75, 0.06), (2.1, w * 0.48, h * 0.5, 0.04)]
    piezas = [objeto("casco", loft(secs, n=24, expo=3.2), [pin], 0.02)]
    # placa clara del lomo (más estrecha que el casco, encima)
    lomo = loft([(-1.7, w * 0.4, 0.06, h * 0.92), (-0.6, w * 0.62, 0.08, h * 1.02), (0.5, w * 0.55, 0.08, h * 1.0),
                 (1.6, w * 0.32, 0.06, h * 0.72), (2.0, w * 0.12, 0.04, h * 0.5)], n=16, expo=3.5)
    piezas.append(objeto("lomo", lomo, [bla], 0.01))
    piezas += par(lambda l: caja((l * w * 1.02, 0.2, h * 0.15), (0.05, 2.2, 0.06), TIRA, 0.0))
    # cabina de cristal (sobresale del casco) con su marco
    c = p["cabina"]
    cab = loft([(c - 0.7, 0.04, 0.04, h * 0.95), (c - 0.35, 0.24, 0.18, h * 1.02), (c + 0.2, 0.28, 0.22, h * 1.06),
                (c + 0.65, 0.15, 0.13, h * 1.0), (c + 0.9, 0.03, 0.03, h * 0.92)], n=20, expo=2.2)
    piezas.append(objeto("cabina", cab, [vid], 0.0))
    piezas.append(caja((0, c - 0.62, h * 1.02), (0.36, 0.08, 0.1), pin))
    if p.get("tomas"):
        piezas += par(lambda l: caja((l * w * 0.92, -0.6, h * 0.45), (0.22, 0.75, 0.22), osc))
        piezas += par(lambda l: caja((l * w * 0.92, -0.25, h * 0.58), (0.24, 0.1, 0.06), pin))
    piezas += par(lambda l: caja((l * w * 0.8, 0.9, h * 0.62), (0.14, 0.9, 0.1), osc))
    piezas += par(lambda l: caja((l * w * 0.8, -1.2, h * 0.6), (0.18, 0.45, 0.1), bla))
    return piezas

def _franja(puntos, d0, d1):
    """Banda entre los desplazamientos verticales d0 y d1 de una polilínea."""
    return [(x, y + d0) for x, y in puntos] + [(x, y + d1) for x, y in reversed(puntos)]

def bordes(puntos, centro, d0, d1, material, z=0.0, g=0.22):
    """Tira a lo largo de una polilínea, tramo a tramo, metida hacia el interior del ala
    (entre d0 y d1 de distancia al borde). No se cruza aunque el contorno sea raro."""
    bm = bmesh.new()
    for (x0, y0), (x1, y1) in zip(puntos, puntos[1:]):
        dx, dy = x1 - x0, y1 - y0
        l = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / l, dx / l
        mx, my = (x0 + x1) / 2, (y0 + y1) / 2
        if (centro[0] - mx) * nx + (centro[1] - my) * ny < 0:
            nx, ny = -nx, -ny
        q = [(x0 + nx * d0, y0 + ny * d0), (x1 + nx * d0, y1 + ny * d0), (x1 + nx * d1, y1 + ny * d1), (x0 + nx * d1, y0 + ny * d1)]
        arriba = [bm.verts.new((qx, qy, z + g / 2)) for qx, qy in q]
        abajo = [bm.verts.new((qx, qy, z - g / 2)) for qx, qy in q]
        bm.faces.new(arriba)
        bm.faces.new(list(reversed(abajo)))
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((arriba[i], abajo[i], abajo[j], arriba[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return espejo(objeto("borde", bm, [material], 0.0, suave=False))

def construir_alas(p, pin, bla, osc, luz):
    C = p["contorno"]
    k = p["punta"]
    ataque, salida = C[:k + 1], C[k:]
    piezas = [espejo(objeto("ala", placa(C, 0.2, 0.07, eje_x=0.5), [pin], 0.02, suave=False))]
    # capa clara interior (el contorno encogido hacia la raíz), un poco más alta
    yc = sum(y for _, y in C) / len(C)
    interior = [(0.55 + (x - 0.5) * 0.5, yc + (y - yc) * 0.55) for x, y in C]
    piezas.append(espejo(objeto("capa", placa(interior, 0.12, 0.06, z=0.09, eje_x=0.55), [bla], 0.015, suave=False)))
    # borde de ataque oscuro + tira de luz detrás de él, y borde de salida oscuro
    centro = (sum(x for x, _ in C) / len(C), yc)
    piezas.append(bordes(ataque, centro, -0.01, 0.07, osc, g=0.2))
    piezas.append(bordes(ataque, centro, 0.1, 0.15, TIRA, g=0.21))
    piezas.append(bordes(salida, centro, -0.01, 0.05, osc, g=0.19))
    if p.get("pods"):
        r, y0, y1 = p["pods"]
        xp = max(x for x, _ in C) - 0.02
        def pod(l):
            return [tubo(l * xp, y0, y1, r, pin, z=0.04, puntas=(0.55, 0.4)),
                    tubo(l * xp, y1 - 0.1, y1 + 0.08, r * 0.45, luz, z=0.06),
                    tubo(l * xp, (y0 + y1) / 2 - 0.08, (y0 + y1) / 2 + 0.08, r * 1.08, bla, z=0.04)]
        piezas += par(pod)
    if p.get("aletas"):
        xt, yt = C[k]
        piezas += par(lambda l: caja((l * xt * 0.7, yt - 0.1, 0.18), (0.06, 0.7, 0.3), bla))
    return piezas

def construir_motor(p, pin, bla, osc, luz, llama):
    piezas = []
    n, sep, r, largo = p["n"], p["sep"], p["radio"], p["largo"]
    frente, atras = -1.3, -1.3 - largo
    for i in range(n):
        x = (i - (n - 1) / 2) * sep * 2
        secs = [(frente, r * 0.7, r * 0.7, 0), (frente - 0.3, r, r, 0.02), (atras + 0.3, r * 0.98, r * 0.98, 0.02), (atras, r * 0.72, r * 0.72, 0)]
        o = objeto("gondola", loft(secs, n=18, expo=2.3), [osc], 0.02)
        o.location.x = x
        piezas.append(o)
        # tapa de color encima de la góndola
        tapa = objeto("tapa", loft([(frente - 0.2, r * 0.55, 0.05, r * 0.95), (atras + 0.5, r * 0.5, 0.05, r * 0.95)], n=12, expo=3), [pin], 0.01)
        tapa.location.x = x
        piezas.append(tapa)
        for yy, rr, m in [(frente - largo * 0.35, 1.08, pin), (atras + 0.22, 1.05, bla)]:
            a = objeto("aro", loft([(yy + 0.08, r * rr, r * rr, 0.02), (yy - 0.08, r * rr, r * rr, 0.02)], n=18, expo=2.3), [m], 0.01)
            a.location.x = x
            piezas.append(a)
        t = objeto("tobera", loft([(atras + 0.02, r * 0.64, r * 0.64, 0), (atras - 0.04, r * 0.58, r * 0.58, 0)], n=18, expo=2.0), [luz], 0.0)
        t.location.x = x
        piezas.append(t)
        f = objeto("llama", loft([(atras - 0.03, r * 0.55, r * 0.3, 0), (atras - 0.3, r * 0.4, r * 0.22, 0), (atras - 0.6, 0.01, 0.01, 0)], n=14, expo=2.0), [llama], 0.0)
        f.location.x = x
        piezas.append(f)
    return piezas

def construir_arma(p, pin, bla, osc, luz):
    largo = p["largo"]
    piezas = [objeto("nariz", loft([(1.85, 0.3, 0.26, 0.05), (1.9 + largo * 0.55, 0.19, 0.16, 0.05), (1.9 + largo, 0.02, 0.02, 0.04)], n=18, expo=2.8), [bla], 0.02)]
    piezas.append(objeto("franja", loft([(1.95, 0.08, 0.05, 0.3), (1.9 + largo * 0.8, 0.04, 0.03, 0.14)], n=10, expo=2.5), [pin], 0.0))
    k = p["canones"]
    for i in range(k):
        x = (i - (k - 1) / 2) * p["sep"] * 2
        lg = largo * (0.85 if k != 3 or i == 1 else 0.65)
        piezas.append(tubo(x, 1.8, 1.9 + lg, 0.075, osc, z=-0.04))
        piezas.append(tubo(x, 1.95, 2.35, 0.11, pin, z=-0.04))
        piezas.append(tubo(x, 1.9 + lg, 1.9 + lg + 0.06, 0.05, luz, z=-0.04))
    return piezas

def construir(nombre, d):
    pin = mat("pin_" + nombre, hexa(d["pintura"]), 0.5, 0.32, paneles=True)
    bla = mat("bla_" + nombre, hexa(d["blanco"]), 0.35, 0.3)
    osc = mat("osc", (0.035, 0.04, 0.055), 0.8, 0.38)
    vid = mat("vid_" + nombre, (0.01, 0.04, 0.1), 0.1, 0.03, emision=hexa(d["luz"]), fuerza=0.5)
    luz = mat("luz_" + nombre, hexa(d["luz"]), 0.0, 0.3, emision=hexa(d["luz"]), fuerza=3.0)
    llama = mat("llama_" + nombre, hexa(d["luz"]), 0.0, 0.5, emision=hexa(d["luz"]), fuerza=1.6)
    global TIRA
    TIRA = mat("tira_" + nombre, hexa(d["luz"]), 0.0, 0.3, emision=hexa(d["luz"]), fuerza=2.2)
    return {
        "motor": construir_motor(d["motor"], pin, bla, osc, luz, llama),
        "alas": construir_alas(d["alas"], pin, bla, osc, luz),
        "casco": construir_casco(d["casco"], pin, bla, osc, vid),
        "arma": construir_arma(d["arma"], pin, bla, osc, luz),
    }

# ---------------------------------------------------------------- render + contorno
def contorno(ruta):
    """Añade un borde oscuro alrededor de lo opaco (se lee sobre cualquier fondo)."""
    img = bpy.data.images.load(ruta)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    a = px[:, :, 3] > 0.35
    borde = np.zeros_like(a)
    for dy in range(-CONTORNO, CONTORNO + 1):
        for dx in range(-CONTORNO, CONTORNO + 1):
            if dx * dx + dy * dy <= CONTORNO * CONTORNO:
                borde |= np.roll(np.roll(a, dy, 0), dx, 1)
    nuevo = borde & (px[:, :, 3] < 0.99)
    tinta = np.array([0.012, 0.01, 0.03], dtype=np.float32)
    al = px[:, :, 3:4]
    px[nuevo, :3] = (px[nuevo, :3] * al[nuevo] + tinta * (1 - al[nuevo]))
    px[nuevo, 3] = 1.0
    img.pixels[:] = px.ravel()
    img.filepath_raw = ruta
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)

def render(ruta, con_contorno=True):
    os.makedirs(os.path.dirname(ruta), exist_ok=True)
    bpy.context.scene.render.filepath = ruta
    bpy.ops.render.render(write_still=True)
    if con_contorno:
        contorno(ruta)

# ---------------------------------------------------------------- enemigos
# 5 razas x 5 modelos (uno nuevo por etapa). Se arman con las mismas piezas que las
# naves, giradas 180° (el juego espera el morro hacia abajo y las gira hacia ti), en un lienzo de
# 84 x RES px (el juego normaliza la escala por el ancho).
RAZAS = {
    "grunt": {"pintura": "c8202e", "blanco": "3a2228", "luz": "ffb03a",
        "contorno": [(0.5, 0.2), (1.4, 0.9), (2.3, 1.5), (2.5, 1.0), (2.0, -0.2), (2.2, -1.2), (1.3, -1.0), (0.5, -1.3)], "punta": 2,
        "casco": (0.5, 0.42), "motor": (2, 0.3, 0.22), "canones": 2},
    "weaver": {"pintura": "7a2fc0", "blanco": "2e2240", "luz": "ff7af0",
        "contorno": [(0.5, 0.5), (1.3, 1.1), (2.0, 2.3), (2.5, 2.2), (2.6, 1.0), (2.2, -0.4), (2.6, -1.4), (1.7, -1.1), (0.5, -1.2)], "punta": 2,
        "casco": (0.55, 0.45), "motor": (2, 0.34, 0.2), "canones": 1},
    "gunner": {"pintura": "d06a12", "blanco": "3a2a1c", "luz": "ffd040",
        "contorno": [(0.5, 0.7), (1.7, 0.7), (1.9, 0.2), (1.9, -1.3), (0.5, -1.4)], "punta": 2, "pods": (0.3, -1.6, 1.0),
        "casco": (0.72, 0.55), "motor": (3, 0.34, 0.22), "canones": 3},
    "diver": {"pintura": "4aa81a", "blanco": "1e3220", "luz": "d4ff6a",
        "contorno": [(0.5, 0.6), (1.6, -0.4), (2.8, -1.0), (2.6, -1.4), (1.5, -1.3), (0.5, -1.5)], "punta": 2,
        "casco": (0.48, 0.4), "motor": (1, 0.0, 0.3), "canones": 1},
    "tank": {"pintura": "3a3ab8", "blanco": "20223e", "luz": "6af2ff",
        "contorno": [(0.5, 0.9), (1.6, 0.9), (2.2, 0.4), (2.2, -1.4), (0.5, -1.6)], "punta": 2, "pods": (0.38, -1.8, 1.2),
        "casco": (0.8, 0.62), "motor": (4, 0.3, 0.2), "canones": 2},
}

def plantilla_enemigo(tipo, m):
    r = RAZAS[tipo]
    k = 1.0 + 0.07 * m                       # cada modelo es un poco más grande
    contorno = [(0.5 + (x - 0.5) * k, y * (1.0 + 0.04 * m)) for x, y in r["contorno"]]
    return {"pintura": r["pintura"], "blanco": r["blanco"], "luz": r["luz"],
        "casco": {"ancho": r["casco"][0] * (1 + 0.05 * m), "alto": r["casco"][1], "cabina": 0.5, "tomas": m >= 1},
        "alas": {"contorno": contorno, "punta": r["punta"], "pods": r.get("pods") if (r.get("pods") or m >= 3) and "pods" in r else ((0.12, -1.5, -0.2) if m >= 3 else None), "aletas": m >= 2},
        "motor": {"n": r["motor"][0] + (1 if m >= 4 and r["motor"][0] < 4 else 0), "sep": max(r["motor"][1], 0.3), "radio": r["motor"][2], "largo": 1.3 + 0.08 * m},
        "arma": {"largo": 1.0 + 0.12 * m, "canones": min(3, r["canones"] + m // 2), "sep": 0.26}}

def render_enemigos():
    tipos = [t for t in RAZAS if not SOLO or t in SOLO.split(",")]
    for tipo in tipos:
        for m in range(5):
            limpiar()
            sc = bpy.context.scene
            sc.render.resolution_x = sc.render.resolution_y = 84 * RES
            partes = construir("%s%d" % (tipo, m), plantilla_enemigo(tipo, m))
            giro = bpy.data.objects.new("giro", None)
            sc.collection.objects.link(giro)
            for lista in partes.values():
                for o in lista:
                    o.parent = giro
            giro.rotation_euler.z = math.pi
            render(os.path.join(RAIZ, "art", "enemigos3d", "%s_%d.png" % (tipo, m)))
            print("ENEMIGO", tipo, m)

def main():
    nombres = [n for n in PLANTILLAS if not SOLO or n in SOLO.split(",")]
    for nombre in nombres:
        limpiar()
        partes = construir(nombre, PLANTILLAS[nombre])
        todas = [o for lista in partes.values() for o in lista]
        for ranura, lista in partes.items():
            for o in todas:
                o.hide_render = o not in lista
            render(os.path.join(SALIDA, "%s_%s.png" % (nombre, ranura)))
        if PRUEBA:
            for o in todas:
                o.hide_render = False
            render(os.path.join(PRUEBAS, "%s.png" % nombre))
        print("NAVE", nombre, "lista")

if __name__ == "__main__":
    if arg("--enemigos", False):
        render_enemigos()
    else:
        main()
