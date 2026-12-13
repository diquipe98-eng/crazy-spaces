"""Jefes 3D de Crazy Space's, renderizados a sprites con las MISMAS medidas que el pixel art.

Así las bocas de fuego de Datos.JEFES (en píxeles de la textura, relativas al centro)
siguen cayendo en su sitio. Se modela en píxeles de textura: P(x, y) pasa a Blender
(1 unidad = 100 px, y hacia abajo en la textura = -Y). Los jefes miran hacia abajo.

Uso:
  flatpak run --filesystem=/media/diego/COSAS org.blender.Blender -b --factory-startup \
      -P "<godot>/tools/blender/jefes3d.py" -- [--solo centinela,vacio]
Sale a art/jefes3d/<id>.png.
"""
import bpy, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import naves3d as N

SALIDA = os.path.join(N.RAIZ, "art", "jefes3d")
SOLO = N.arg("--solo", "")
TAM = {"centinela": (680, 440), "mecanico": (732, 267), "colmena": (720, 496), "overlord": (944, 295), "vacio": (600, 600)}
K = 100.0

def P(x, y):
    return (x / K, -y / K)

def cuerpo(cx, y0, y1, anchos, alto, m, expo=3.0, z=0.0, bisel=0.03):
    """Casco a lo largo de y (px) con semianchos repartidos de y0 a y1."""
    n = len(anchos)
    secs = []
    for i, w in enumerate(anchos):
        y = y0 + (y1 - y0) * i / (n - 1)
        secs.append((-y / K, w / K, alto / K * (0.55 + 0.45 * (w / max(anchos))), z))
    o = N.objeto("cuerpo", N.loft(secs, n=28, expo=expo), [m], bisel)
    o.location.x = cx / K
    return o

def esfera(x, y, r, m, z=0.0, aplasta=0.8):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=r / K, location=(x / K, -y / K, z))
    o = bpy.context.active_object
    o.scale.z = aplasta
    bpy.ops.object.shade_smooth()
    o.data.materials.append(m)
    return o

def tubo(x, y0, y1, r, m, z=0.0, puntas=(1.0, 1.0)):
    return N.tubo(x / K, -y0 / K, -y1 / K, r / K, m, z=z, puntas=puntas)

def placa(contorno, grosor, m, z=0.0, espejo=True, bisel=0.02):
    pts = [P(x, y) for x, y in contorno]
    o = N.objeto("placa", N.placa(pts, grosor / K, grosor / K * 0.6, z=z), [m], bisel, suave=False)
    return N.espejo(o) if espejo else o

def caja(x, y, w, h, alto, m, z=0.0):
    return N.caja((x / K, -y / K, z), (w / K, h / K, alto / K), m)

def luz(x, y, r, m_luz, m_marco, z=0.2):
    """Ojo/luz: esfera brillante dentro de un aro oscuro (siempre por encima del casco)."""
    z = z + 1.2
    esfera(x, y, r * 1.35, m_marco, z=z - 0.05, aplasta=0.5)
    esfera(x, y, r, m_luz, z=z, aplasta=0.6)

def materiales(nombre, casco, claro, acento):
    return {
        "casco": N.mat(nombre + "_casco", N.hexa(casco), 0.55, 0.38, paneles=True),
        "claro": N.mat(nombre + "_claro", N.hexa(claro), 0.25, 0.5, paneles=True),
        "osc": N.mat(nombre + "_osc", (0.03, 0.03, 0.05), 0.8, 0.4),
        "luz": N.mat(nombre + "_luz", N.hexa(acento), 0.0, 0.3, emision=N.hexa(acento), fuerza=1.4),
        "tira": N.mat(nombre + "_tira", N.hexa(acento), 0.0, 0.3, emision=N.hexa(acento), fuerza=1.1),
    }

# ---------------------------------------------------------------- los cinco
def centinela():
    M = materiales("centinela", "4a5a72", "8a9ab0", "ff9a3c")
    cuerpo(0, -205, 175, [60, 115, 135, 135, 125, 95, 55], 90, M["casco"])
    cuerpo(0, -150, 120, [30, 60, 70, 65, 40], 100, M["claro"], z=0.08)
    placa([(45, -150), (115, -212), (138, -198), (80, -128)], 30, M["osc"])     # cuernos
    luz(0, -160, 20, M["luz"], M["osc"], z=0.55)                                # ojo
    luz(2, 14, 40, M["luz"], M["osc"], z=0.75)                                  # núcleo
    for l in (-1, 1):
        caja(l * 160, 10, 70, 60, 50, M["osc"])                                 # brazos
        cuerpo(l * 250, -95, 120, [45, 72, 78, 74, 50], 75, M["casco"])        # cápsulas
        caja(l * 250, -45, 150, 16, 80, M["tira"], z=0.05)                     # franja naranja
        luz(l * 318, 18, 10, M["luz"], M["osc"], z=0.2)
        tubo(l * 202, 110, 200, 20, M["osc"], puntas=(1, 0.9))                 # cañones
        caja(l * 202, 200, 52, 14, 30, M["tira"])
    caja(0, 205, 50, 14, 30, M["tira"])

def mecanico():
    M = materiales("mecanico", "3a4a7a", "a8b4d8", "ff5c79")
    placa([(50, -55), (200, -70), (330, -45), (366, -5), (340, 40), (200, 45), (50, 60)], 40, M["casco"])
    placa([(60, -40), (210, -52), (320, -30), (300, 0), (190, 10), (60, 20)], 46, M["claro"], z=0.04)
    cuerpo(0, -125, 125, [35, 70, 90, 88, 70, 40], 90, M["casco"])
    cuerpo(0, -100, 80, [15, 35, 42, 30], 100, M["claro"], z=0.1)
    luz(0, 10, 28, M["luz"], M["osc"], z=0.7)
    tubo(0, 100, 133, 24, M["luz"])
    for l in (-1, 1):
        esfera(l * 100, -27, 30, M["osc"], z=0.3, aplasta=0.6)                  # torretas
        tubo(l * 100, -27, 40, 9, M["claro"], z=0.45)
        tubo(l * 50, -133, -90, 5, M["osc"], z=0.3)                            # antenas
        esfera(l * 50, -130, 8, M["luz"], z=0.35)
        tubo(l * 294, -60, 70, 28, M["osc"], puntas=(0.7, 0.8))                # motores de ala
        tubo(l * 294, 70, 118, 18, M["luz"], puntas=(0.9, 0.05))
        caja(l * 200, -40, 20, 70, 40, M["tira"], z=0.05)

def colmena():
    M = materiales("colmena", "5e4290", "a89ad8", "7dff6a")
    ala = N.mat("colmena_ala", N.hexa("b8b0e8"), 0.1, 0.15)
    placa([(60, -60), (250, -190), (350, -160), (318, -95), (90, -20)], 14, ala)
    placa([(60, 0), (290, 30), (330, 105), (210, 118), (60, 45)], 14, ala)
    for c in ([(80, -30), (250, -150), (320, -110)], [(80, 15), (280, 60), (300, 100)]):
        placa([(x, y) for x, y in c] + [(x - 6, y + 8) for x, y in reversed(c)], 18, M["osc"], z=0.02)
    for a, b in [((40, 30), (220, 150)), ((40, 60), (170, 200)), ((30, 80), (110, 240))]:   # patas
        placa([a, b, (b[0] + 10, b[1] - 6), (a[0] + 10, a[1] - 6)], 14, M["osc"], z=-0.05)
    esfera(0, -170, 72, M["casco"], z=0.2, aplasta=0.7)                         # cabeza
    esfera(0, -26, 80, M["casco"], z=0.25, aplasta=0.7)                         # tórax
    cuerpo(0, 40, 215, [55, 62, 55, 40, 18], 70, M["casco"], expo=2.2)          # abdomen
    for y in (75, 120, 165):
        caja(0, y, 100 - (y - 75) * 0.5, 8, 70, M["osc"], z=0.05)
    luz(2, -26, 24, M["luz"], M["osc"], z=0.8)
    for l in (-1, 1):
        luz(l * 40, -185, 14, M["luz"], M["osc"], z=0.65)
        luz(l * 26, 85, 11, M["luz"], M["osc"], z=0.5)
        tubo(l * 78, 150, 230, 11, M["osc"], puntas=(1, 0.2))                  # aguijones
        esfera(l * 78, 212, 9, M["luz"], z=0.15)
        esfera(l * 318, -110, 10, M["luz"], z=0.1)

def overlord():
    M = materiales("overlord", "3a2a5e", "8a78b8", "ff3d5a")
    placa([(80, -60), (250, -85), (400, -45), (472, 8), (420, 42), (250, 32), (80, 62)], 44, M["casco"])
    placa([(90, -45), (250, -66), (380, -32), (430, 6), (250, 12), (90, 30)], 50, M["claro"], z=0.04)
    placa([(120, -5), (420, 0), (430, 8), (120, 14)], 54, M["tira"], z=0.05)
    cuerpo(0, -147, 147, [30, 80, 112, 115, 100, 60, 25], 110, M["casco"])
    cuerpo(0, -120, 110, [12, 40, 52, 45, 18], 120, M["claro"], z=0.12)
    placa([(30, -110), (60, -147), (75, -140), (55, -100)], 40, M["osc"], z=0.2)   # cuernos
    luz(0, 2, 32, M["luz"], M["osc"], z=0.9)
    for l in (-1, 1):
        cuerpo(l * 118, 20, 135, [22, 34, 34, 28], 60, M["osc"], expo=2.2)     # cañones
        esfera(l * 118, 118, 16, M["luz"], z=0.2)
        luz(l * 368, -2, 24, M["luz"], M["osc"], z=0.35)
        luz(l * 230, 0, 13, M["luz"], M["osc"], z=0.35)
        placa([(l * 300, -60), (l * 330, -110), (l * 345, -100), (l * 330, -55)], 30, M["osc"], espejo=False)

def vacio():
    M = materiales("vacio", "3e2050", "7a5898", "ff4ab8")
    import bmesh
    def aro(r0, r1, alto, m, z=0.0):
        n = 96
        bm = bmesh.new()
        capas = []
        for zz in (z - alto / 2, z + alto / 2):
            capas.append(([bm.verts.new((r0 / K * math.cos(a), r0 / K * math.sin(a), zz)) for a in (math.tau * k / n for k in range(n))],
                          [bm.verts.new((r1 / K * math.cos(a), r1 / K * math.sin(a), zz)) for a in (math.tau * k / n for k in range(n))]))
        (bi, be), (ai, ae) = capas
        for k in range(n):
            j = (k + 1) % n
            bm.faces.new((ai[k], ae[k], ae[j], ai[j]))
            bm.faces.new((bi[j], be[j], be[k], bi[k]))
            bm.faces.new((ae[k], be[k], be[j], ae[j]))
            bm.faces.new((ai[j], bi[j], bi[k], ai[k]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return N.objeto("aro", bm, [m], 0.03)
    for k in range(8):                                                           # púas
        a = math.tau * k / 8 - math.pi / 2
        c, s = math.cos(a), math.sin(a)
        nx, ny = -s, c
        pts = [(c * 235 + nx * 28, s * 235 + ny * 28), (c * 300, s * 300), (c * 235 - nx * 28, s * 235 - ny * 28)]
        placa(pts, 34, M["osc"], espejo=False)
    aro(185, 250, 0.55, M["casco"])
    aro(196, 206, 0.62, M["tira"])
    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=1.9, depth=0.15, location=(0, 0, -0.1))
    disco = bpy.context.active_object
    disco.data.materials.append(N.mat("vacio_disco", (0.03, 0.01, 0.05), 0.6, 0.3))
    aro(48, 80, 0.5, M["claro"], z=0.2)
    luz(-2, -2, 46, M["luz"], M["osc"], z=0.5)
    for k in range(8):
        a = math.tau * k / 8 + math.pi / 8
        luz(math.cos(a) * 218, math.sin(a) * 218, 9, M["luz"], M["osc"], z=0.35)
    for l in (-1, 1):
        luz(l * 230, -2, 20, M["luz"], M["osc"], z=0.4)
        luz(l * 222, 128, 13, M["luz"], M["osc"], z=0.4)

JEFES = {"centinela": centinela, "mecanico": mecanico, "colmena": colmena, "overlord": overlord, "vacio": vacio}

if __name__ == "__main__":
    for nombre, f in JEFES.items():
        if SOLO and nombre not in SOLO.split(","):
            continue
        N.limpiar()
        sc = bpy.context.scene
        w, h = TAM[nombre]
        sc.render.resolution_x, sc.render.resolution_y = w, h
        sc.camera.data.ortho_scale = max(w, h) / K
        N.CONTORNO = 4
        f()
        N.render(os.path.join(SALIDA, nombre + ".png"))
        print("JEFE", nombre)
