"""Entorno 3D de Crazy Space's: asteroides y planetas renderizados a sprites HD.

Uso (Blender sin interfaz; ruta absoluta del script, entre comillas por el espacio):
  flatpak run --filesystem=/media/diego/COSAS org.blender.Blender -b --factory-startup \
      -P "<godot>/tools/blender/entorno3d.py" -- [--solo asteroides|planetas]

Sale a art/entorno/:
  asteroide_<roca|hielo|duro>_<n>.png  rocas con relieve (duro = vetas naranjas: no se rompe)
  planeta_<n>.png                      planetas de fondo, uno por etapa (con su atmósfera)
Reutiliza la escena, luces y contorno de naves3d.py.
"""
import bpy, math, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import naves3d as N

SALIDA = os.path.join(N.RAIZ, "art", "entorno")
SOLO = N.arg("--solo", "")

def nodo(nt, tipo, **entradas):
    n = nt.nodes.new(tipo)
    for k, v in entradas.items():
        n.inputs[k].default_value = v
    return n

def rampa(nt, colores):
    r = nt.nodes.new("ShaderNodeValToRGB")
    el = r.color_ramp.elements
    while len(el) < len(colores):
        el.new(0.5)
    for e, (pos, hx) in zip(el, colores):
        e.position = pos
        e.color = (*N.hexa(hx), 1)
    return r

def bsdf(m):
    return next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")

# ---------------------------------------------------------------- asteroides
ROCAS = {
    "roca": [(0.0, "2a2220"), (0.45, "6b5644"), (0.75, "9c8468"), (1.0, "c8b090")],
    "hielo": [(0.0, "1c3048"), (0.45, "4f86b0"), (0.75, "9cc8e8"), (1.0, "e8f6ff")],
    "duro": [(0.0, "1a1418"), (0.5, "3e3438"), (1.0, "6a5a58")],
}

def mat_roca(tipo, semilla):
    m = bpy.data.materials.new("roca_%s_%d" % (tipo, semilla))
    m.use_nodes = True
    nt = m.node_tree
    p = bsdf(m)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    ru = nodo(nt, "ShaderNodeTexNoise", Scale=2.5, Detail=8.0, Roughness=0.62)
    ru.noise_dimensions = "4D"
    ru.inputs["W"].default_value = semilla * 1.7
    nt.links.new(tc.outputs["Object"], ru.inputs["Vector"])
    r = rampa(nt, ROCAS[tipo])
    nt.links.new(ru.outputs["Fac"], r.inputs["Fac"])
    nt.links.new(r.outputs["Color"], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = 0.35 if tipo == "hielo" else 0.85
    p.inputs["Metallic"].default_value = 0.0
    # relieve fino: cráteres (voronoi) + grano
    vo = nodo(nt, "ShaderNodeTexVoronoi", Scale=4.0)
    nt.links.new(tc.outputs["Object"], vo.inputs["Vector"])
    bu = nodo(nt, "ShaderNodeBump", Strength=0.6)
    mx = nt.nodes.new("ShaderNodeMath")
    mx.operation = "ADD"
    nt.links.new(vo.outputs["Distance"], mx.inputs[0])
    nt.links.new(ru.outputs["Fac"], mx.inputs[1])
    nt.links.new(mx.outputs[0], bu.inputs["Height"])
    nt.links.new(bu.outputs["Normal"], p.inputs["Normal"])
    if tipo == "duro":
        # vetas de magma: las grietas del voronoi brillan naranja
        gr = nodo(nt, "ShaderNodeTexVoronoi", Scale=1.4)
        try:
            gr.feature = "DISTANCE_TO_EDGE"
        except Exception:
            pass
        nt.links.new(tc.outputs["Object"], gr.inputs["Vector"])
        cr = rampa(nt, [(0.0, "ff9d42"), (0.025, "000000")])
        nt.links.new(gr.outputs["Distance"], cr.inputs["Fac"])
        for clave in ("Emission Color", "Emission"):
            if clave in p.inputs:
                nt.links.new(cr.outputs["Color"], p.inputs[clave])
                break
        p.inputs["Emission Strength"].default_value = 4.0
    if tipo == "hielo":
        p.inputs["Coat Weight"].default_value = 0.6
    return m

def asteroide(tipo, semilla):
    random.seed(semilla)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=5, radius=3.0)
    o = bpy.context.active_object
    o.scale = (random.uniform(0.8, 1.0), random.uniform(0.62, 0.95), random.uniform(0.55, 0.8))
    # forma grande irregular + cráteres
    for nombre, tipo_tex, escala, fuerza in [("forma", "CLOUDS", 1.6, 1.0), ("crater", "VORONOI", 0.55, -0.35)]:
        t = bpy.data.textures.new("%s%d" % (nombre, semilla), tipo_tex)
        t.noise_scale = escala
        if tipo_tex == "VORONOI":
            t.distance_metric = "DISTANCE"
        d = o.modifiers.new(nombre, "DISPLACE")
        d.texture = t
        d.texture_coords = "OBJECT"
        d.strength = fuerza
        d.mid_level = 0.5
    o.rotation_euler = (random.uniform(0, 6.28), random.uniform(0, 6.28), random.uniform(0, 6.28))
    bpy.ops.object.shade_smooth()
    o.data.materials.append(mat_roca(tipo, semilla))
    return o

def render_asteroides():
    tipos = [("roca", 6), ("hielo", 3), ("duro", 3)]
    for tipo, n in tipos:
        for i in range(n):
            N.limpiar()
            sc = bpy.context.scene
            sc.render.resolution_x = sc.render.resolution_y = 80 * N.RES   # 80 del juego
            sc.camera.data.ortho_scale = 8.0
            asteroide(tipo, 1000 * len(tipo) + i * 37 + 5)
            N.render(os.path.join(SALIDA, "asteroide_%s_%d.png" % (tipo, i)))
            print("ASTEROIDE", tipo, i)

# ---------------------------------------------------------------- planetas
# Uno por etapa (se repiten en bucle). Luz lateral fuerte: se ven como medialunas.
PLANETAS = [
    {"tipo": "roca", "colores": [(0.0, "2a1c3a"), (0.4, "5a3a78"), (0.6, "8a62a8"), (1.0, "d0b0e8")], "atm": "9a6cff", "escala": 3.0},
    {"tipo": "gas", "colores": [(0.0, "6a3018"), (0.3, "c07038"), (0.55, "f0c080"), (0.75, "a84a28"), (1.0, "ffe0b0")], "atm": "ffb070", "anillo": "e8c8a0"},
    {"tipo": "hielo", "colores": [(0.0, "1a3858"), (0.45, "4f9ad0"), (0.7, "b0e0ff"), (1.0, "ffffff")], "atm": "7ad8ff", "escala": 2.2},
    {"tipo": "lava", "colores": [(0.0, "120808"), (0.5, "3a1c18"), (1.0, "6a4038")], "atm": "ff5a3a", "escala": 2.6},
    {"tipo": "gas", "colores": [(0.0, "0e3a3a"), (0.35, "1f8f8e"), (0.6, "7de0c8"), (0.8, "2a6a7a"), (1.0, "d0fff0")], "atm": "6af2d0"},
    {"tipo": "roca", "colores": [(0.0, "2a0e1e"), (0.4, "7a2a4a"), (0.7, "d05a7a"), (1.0, "ffc0d0")], "atm": "ff6fb0", "escala": 4.0, "anillo": "ffb0d8"},
]

def mat_planeta(i, d):
    m = bpy.data.materials.new("planeta%d" % i)
    m.use_nodes = True
    nt = m.node_tree
    p = bsdf(m)
    p.inputs["Roughness"].default_value = 0.8
    tc = nt.nodes.new("ShaderNodeTexCoord")
    if d["tipo"] == "gas":
        # franjas: ondas en Z deformadas por ruido
        ru = nodo(nt, "ShaderNodeTexNoise", Scale=1.5, Detail=6.0)
        nt.links.new(tc.outputs["Object"], ru.inputs["Vector"])
        wa = nodo(nt, "ShaderNodeTexWave", Scale=1.2, Distortion=6.0, Detail=4.0)
        wa.bands_direction = "Z"
        mezcla = nt.nodes.new("ShaderNodeVectorMath")
        mezcla.operation = "ADD"
        nt.links.new(tc.outputs["Object"], mezcla.inputs[0])
        nt.links.new(ru.outputs["Color"], mezcla.inputs[1])
        nt.links.new(mezcla.outputs[0], wa.inputs["Vector"])
        fuente = wa.outputs["Fac"]
    else:
        ru = nodo(nt, "ShaderNodeTexNoise", Scale=d.get("escala", 3.0), Detail=10.0, Roughness=0.6)
        nt.links.new(tc.outputs["Object"], ru.inputs["Vector"])
        fuente = ru.outputs["Fac"]
        bu = nodo(nt, "ShaderNodeBump", Strength=0.35)
        nt.links.new(ru.outputs["Fac"], bu.inputs["Height"])
        nt.links.new(bu.outputs["Normal"], p.inputs["Normal"])
    r = rampa(nt, d["colores"])
    nt.links.new(fuente, r.inputs["Fac"])
    nt.links.new(r.outputs["Color"], p.inputs["Base Color"])
    if d["tipo"] == "lava":
        gr = nodo(nt, "ShaderNodeTexVoronoi", Scale=2.2)
        try:
            gr.feature = "DISTANCE_TO_EDGE"
        except Exception:
            pass
        nt.links.new(tc.outputs["Object"], gr.inputs["Vector"])
        cr = rampa(nt, [(0.0, "ffa040"), (0.02, "000000")])
        nt.links.new(gr.outputs["Distance"], cr.inputs["Fac"])
        for clave in ("Emission Color", "Emission"):
            if clave in p.inputs:
                nt.links.new(cr.outputs["Color"], p.inputs[clave])
                break
        p.inputs["Emission Strength"].default_value = 3.0
    if d["tipo"] == "hielo" and "Coat Weight" in p.inputs:
        p.inputs["Coat Weight"].default_value = 0.5
    return m

def mat_atmosfera(d):
    """Halo: emisión que crece hacia el borde (fresnel), transparente en el centro."""
    m = bpy.data.materials.new("atm")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    sal = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.35
    pw = nt.nodes.new("ShaderNodeMath")
    pw.operation = "POWER"
    pw.inputs[1].default_value = 4.0
    nt.links.new(lw.outputs["Facing"], pw.inputs[0])
    em = nodo(nt, "ShaderNodeEmission", Strength=1.6)
    em.inputs["Color"].default_value = (*N.hexa(d["atm"]), 1)
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mx = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(pw.outputs[0], mx.inputs[0])
    nt.links.new(tr.outputs[0], mx.inputs[1])
    nt.links.new(em.outputs[0], mx.inputs[2])
    nt.links.new(mx.outputs[0], sal.inputs["Surface"])
    try:
        m.surface_render_method = "BLENDED"
    except Exception:
        m.blend_method = "BLEND"
    return m

def mat_anillo(color):
    m = bpy.data.materials.new("anillo")
    m.use_nodes = True
    nt = m.node_tree
    p = bsdf(m)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    ln = nt.nodes.new("ShaderNodeVectorMath")
    ln.operation = "LENGTH"
    nt.links.new(tc.outputs["Object"], ln.inputs[0])
    wa = nodo(nt, "ShaderNodeTexWave", Scale=6.0, Distortion=1.5, Detail=3.0)
    wa.wave_type = "RINGS"
    nt.links.new(tc.outputs["Object"], wa.inputs["Vector"])
    r = rampa(nt, [(0.0, "3a2a30"), (0.5, color), (1.0, "ffffff")])
    nt.links.new(wa.outputs["Fac"], r.inputs["Fac"])
    nt.links.new(r.outputs["Color"], p.inputs["Base Color"])
    al = nt.nodes.new("ShaderNodeMath")
    al.operation = "MULTIPLY_ADD"
    al.inputs[1].default_value = 0.6
    al.inputs[2].default_value = 0.35
    nt.links.new(wa.outputs["Fac"], al.inputs[0])
    nt.links.new(al.outputs[0], p.inputs["Alpha"])
    p.inputs["Roughness"].default_value = 0.6
    return m

def anillo(r0, r1, n=160):
    """Corona plana entre r0 y r1."""
    import bmesh
    bm = bmesh.new()
    vi = [bm.verts.new((r0 * math.cos(a), r0 * math.sin(a), 0)) for a in (2 * math.pi * k / n for k in range(n))]
    ve = [bm.verts.new((r1 * math.cos(a), r1 * math.sin(a), 0)) for a in (2 * math.pi * k / n for k in range(n))]
    for k in range(n):
        j = (k + 1) % n
        bm.faces.new((vi[k], ve[k], ve[j], vi[j]))
    me = bpy.data.meshes.new("anillo")
    bm.to_mesh(me)
    o = bpy.data.objects.new("anillo", me)
    bpy.context.scene.collection.objects.link(o)
    return o

def render_planetas():
    for i, d in enumerate(PLANETAS):
        N.limpiar()
        sc = bpy.context.scene
        sc.render.resolution_x = sc.render.resolution_y = 512
        sc.camera.data.ortho_scale = 10.0
        sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.05
        # una sola luz lateral dura (el sol de la etapa) + contraluz del color de la atmósfera
        for o in [o for o in sc.objects if o.type == "LIGHT"]:
            bpy.data.objects.remove(o)
        for nombre, energia, rot, color in [("sol", 6.0, (math.radians(-30), math.radians(-95), 0), (1, 0.96, 0.9)),
                                             ("rebote", 0.25, (math.radians(30), math.radians(80), 0), N.hexa(d["atm"]))]:
            l = bpy.data.lights.new(nombre, "SUN")
            l.energy = energia
            l.color = color
            o = bpy.data.objects.new(nombre, l)
            o.rotation_euler = rot
            sc.collection.objects.link(o)
        radio = 3.2 if "anillo" in d else 3.9
        bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=radio)
        pl = bpy.context.active_object
        bpy.ops.object.shade_smooth()
        pl.data.materials.append(mat_planeta(i, d))
        pl.rotation_euler = (math.radians(70), math.radians(15 * i), 0)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=radio * 1.07)
        at = bpy.context.active_object
        bpy.ops.object.shade_smooth()
        at.data.materials.append(mat_atmosfera(d))
        if "anillo" in d:
            an = anillo(radio * 1.3, radio * 2.0)
            an.data.materials.append(mat_anillo(d["anillo"]))
            an.rotation_euler = (math.radians(68), math.radians(-18), math.radians(20))
        N.render(os.path.join(SALIDA, "planeta_%d.png" % i), con_contorno=False)
        print("PLANETA", i)

if __name__ == "__main__":
    if SOLO in ("", "asteroides"):
        render_asteroides()
    if SOLO in ("", "planetas"):
        render_planetas()
