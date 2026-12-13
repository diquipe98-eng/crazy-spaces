"""Montaje de videos de Crazy Space's a partir de tomas grabadas con tests/grabar.tscn.

    python3 -I tools/video/montaje.py <carpeta_tomas> <carpeta_salida>

Saca tres videos:
  trailer.mp4        1920x1080, ~35 s, cortes al compás (185 bpm), títulos y cierre con el logo
  gameplay.mp4       1920x1080, ~50 s, tomas más largas con el sonido del juego
  vertical.mp4       1080x1920, ~22 s, para Shorts / TikTok / Reels

Cada toma se puntúa por segundo (movimiento entre cuadros + color) y se usan solo
los tramos más intensos. Música CC0 del propio juego (ver CREDITOS.md).
"""
import os
import re
import subprocess
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FUENTE = os.path.join(RAIZ, "art/fuente/CrazyPixel-Regular.ttf")
LOGO = os.path.join(RAIZ, "art/menu/logo.png")
MUSICA = os.path.join(RAIZ, "audio/musica")
URL = "diquipe98-eng.github.io/crazy-spaces"
FPS = 60
TOMAS, SALIDA = sys.argv[1], sys.argv[2]
TMP = os.path.join(SALIDA, "_tmp")
os.makedirs(TMP, exist_ok=True)


def ff(*args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def duracion(ruta):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", ruta],
                       capture_output=True, text=True, check=True)
    return float(r.stdout)


# ---------- intensidad ----------
def intensidad(ruta):
    """Lista de puntuaciones por décima de segundo."""
    cache = os.path.join(TMP, os.path.basename(ruta) + ".int")
    if not os.path.exists(cache):
        r = subprocess.run(["ffmpeg", "-v", "error", "-i", ruta, "-vf",
                            "fps=10,scale=320:180,tblend=all_mode=difference,signalstats,"
                            "metadata=print:key=lavfi.signalstats.YAVG:file=-",
                            "-f", "null", "-"], capture_output=True, text=True)
        movs = [float(x) for x in re.findall(r"YAVG=([\d.]+)", r.stdout)]
        r = subprocess.run(["ffmpeg", "-v", "error", "-i", ruta, "-vf",
                            "fps=10,scale=320:180,signalstats,metadata=print:key=lavfi.signalstats.SATAVG:file=-",
                            "-f", "null", "-"], capture_output=True, text=True)
        sats = [float(x) for x in re.findall(r"SATAVG=([\d.]+)", r.stdout)]
        n = min(len(movs), len(sats))
        with open(cache, "w") as f:
            f.write("\n".join(str(movs[i] * 3.0 + sats[i] * 0.25) for i in range(n)))
    return [float(x) for x in open(cache).read().split()]


def mejores(toma, largo, cuantos, desde=1.0, separacion=None):
    """Los `cuantos` tramos de `largo` s más intensos de la toma (sin solaparse)."""
    p = intensidad(os.path.join(TOMAS, toma + ".avi"))
    w = max(1, int(largo * 10))
    sep = int((separacion or largo) * 10)
    cand = []
    for i in range(int(desde * 10), len(p) - w):
        cand.append((sum(p[i:i + w]) / w, i))
    cand.sort(reverse=True)
    elegidos = []
    for v, i in cand:
        if all(abs(i - j) >= sep for j in elegidos):
            elegidos.append(i)
        if len(elegidos) == cuantos:
            break
    return [i / 10.0 for i in sorted(elegidos)]


# ---------- textos ----------
def texto_png(nombre, lineas, tam=(1920, 1080), y=None, alto=120, color=(255, 211, 77), sombra=True):
    img = Image.new("RGBA", tam, (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    total = 0
    fuentes = []
    for i, l in enumerate(lineas):
        t = alto if i == 0 else int(alto * 0.42)
        f = ImageFont.truetype(FUENTE, t)
        while f.getbbox(l)[2] > tam[0] * 0.88 and t > 12:   # que quepa a lo ancho
            t = int(t * 0.92)
            f = ImageFont.truetype(FUENTE, t)
        fuentes.append(f)
        total += f.getbbox(l)[3] + 24
    yy = (tam[1] - total) // 2 if y is None else y
    capa = Image.new("RGBA", tam, (0, 0, 0, 0))
    dc = ImageDraw.Draw(capa)
    for i, l in enumerate(lineas):
        f = fuentes[i]
        w = f.getbbox(l)[2]
        x = (tam[0] - w) // 2
        c = color if i == 0 else (230, 236, 255)
        if sombra:
            for dx, dy in [(-6, 0), (6, 0), (0, -6), (0, 6), (6, 6), (-6, 6), (6, -6), (-6, -6)]:
                dc.text((x + dx, yy + dy), l, font=f, fill=(11, 7, 20, 255))
        d.text((x, yy), l, font=f, fill=c + (255,))
        yy += f.getbbox(l)[3] + 24
    capa = capa.filter(ImageFilter.GaussianBlur(2))
    capa.alpha_composite(img)
    ruta = os.path.join(TMP, nombre + ".png")
    capa.save(ruta)
    return ruta


def logo_png(nombre, ancho, tam=(1920, 1080), y=None, sub=None):
    img = Image.new("RGBA", tam, (0, 0, 0, 0))
    lg = Image.open(LOGO).convert("RGBA")
    lg = lg.resize((ancho, int(lg.height * ancho / lg.width)), Image.LANCZOS)
    yy = (tam[1] - lg.height) // 2 if y is None else y
    img.alpha_composite(lg, ((tam[0] - lg.width) // 2, yy))
    if sub:
        t = Image.open(texto_png(nombre + "_t", sub, tam, y=yy + lg.height + 10, alto=78))
        img.alpha_composite(t)
    ruta = os.path.join(TMP, nombre + ".png")
    img.save(ruta)
    return ruta


# ---------- segmentos ----------
SEG_V = "libx264 -preset medium -crf 17 -pix_fmt yuv420p -r 60".split()
SEG_A = ["-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2"]


def segmento(salida, toma, ini, dur, texto=None, golpe=True, oscuro=0.0, tam=(1920, 1080), vertical=False,
             zoom=1.0):
    """Corta una toma, la escala, y le pone destello blanco de entrada, golpe de zoom y título."""
    w, h = tam
    filtros = []
    if vertical:
        # juego en el centro, fondo con la misma toma ampliada y desenfocada
        # juego recortado al centro de la acción (1080x1100) entre el logo y el texto
        filtros.append(f"[0:v]split[f][g];[f]scale=-2:{h},crop={w}:{h},boxblur=24:2,eq=brightness=-0.3[fondo];"
                       f"[g]scale=-2:1100:flags=lanczos,crop={w}:1100[j];[fondo][j]overlay=0:400[b]")
    else:
        z = f"{zoom}*(1+0.07*max(0\\,1-t/0.35))" if golpe else f"{zoom}"
        filtros.append(f"[0:v]scale=w='trunc({w}*{z}/2)*2':h='trunc({h}*{z}/2)*2':eval=frame:flags=lanczos,"
                       f"crop={w}:{h}[b]")
    ult = "b"
    if oscuro:
        filtros.append(f"[{ult}]eq=brightness={-oscuro}:saturation=0.8[o]")
        ult = "o"
    if golpe:
        filtros.append(f"[{ult}]fade=t=in:st=0:d=0.12:color=white[fl]")
        ult = "fl"
    entradas = ["-ss", f"{ini:.2f}", "-t", f"{dur:.3f}", "-i", os.path.join(TOMAS, toma + ".avi")]
    if texto:
        entradas += ["-loop", "1", "-t", f"{dur:.3f}", "-i", texto]
        filtros.append(f"[1:v]format=rgba,fade=t=in:st=0.05:d=0.15:alpha=1,"
                       f"scale=w='iw*(1+0.25*max(0\\,1-t/0.18))':h='ih*(1+0.25*max(0\\,1-t/0.18))':eval=frame[tx];"
                       f"[{ult}][tx]overlay=(W-w)/2:(H-h)/2:shortest=1[v]")
        ult = "v"
    ff(*entradas, "-filter_complex", ";".join(filtros), "-map", f"[{ult}]", "-map", "0:a",
       "-c:v", *SEG_V, *SEG_A, "-t", f"{dur:.3f}", salida)
    return salida


def tarjeta(salida, png, dur, tam=(1920, 1080), fondo_toma=None, ini=0.0):
    """Cierre: logo y textos sobre una toma oscurecida (o negro)."""
    w, h = tam
    if fondo_toma:
        ent = ["-ss", f"{ini:.2f}", "-t", f"{dur:.3f}", "-i", os.path.join(TOMAS, fondo_toma + ".avi")]
        base = f"[0:v]scale=-2:{h}:flags=lanczos,crop={w}:{h},boxblur=6:1,eq=brightness=-0.32[b]"
        audio = ["-map", "0:a"]
    else:
        ent = ["-f", "lavfi", "-t", f"{dur:.3f}", "-i", f"color=c=0x070814:s={w}x{h}:r=60",
               "-f", "lavfi", "-t", f"{dur:.3f}", "-i", "anullsrc=r=48000:cl=stereo"]
        base = "[0:v]null[b]"
        audio = ["-map", "1:a"]
    n = len([e for e in ent if e == "-i"])
    ent += ["-loop", "1", "-t", f"{dur:.3f}", "-i", png]
    f = (f"{base};[{n}:v]format=rgba,fade=t=in:st=0:d=0.25:alpha=1,"
         f"scale=w='iw*(1+0.12*max(0\\,1-t/0.4))':h='ih*(1+0.12*max(0\\,1-t/0.4))':eval=frame[l];"
         f"[b][l]overlay=(W-w)/2:(H-h)/2:shortest=1,fade=t=in:st=0:d=0.15:color=white[v]")
    ff(*ent, "-filter_complex", f, "-map", "[v]", *audio, "-c:v", *SEG_V, *SEG_A, "-t", f"{dur:.3f}", salida)
    return salida


def unir(salida, segmentos, musica, vol_juego=0.55, vol_musica=1.0, inicio_musica=0.0):
    lista = os.path.join(TMP, os.path.basename(salida) + ".txt")
    with open(lista, "w") as f:
        for seg_ in segmentos:   # comillas simples escapadas: la ruta lleva "Crazy space's"
            f.write("file '" + os.path.abspath(seg_).replace("'", "'\\''") + "'\n")
    junto = os.path.join(TMP, "junto_" + os.path.basename(salida))
    ff("-f", "concat", "-safe", "0", "-i", lista, "-c", "copy", junto)
    d = duracion(junto)
    ff("-i", junto, "-ss", f"{inicio_musica}", "-i", os.path.join(MUSICA, musica),
       "-filter_complex",
       f"[0:a]volume={vol_juego}[j];[1:a]volume={vol_musica},afade=t=out:st={d - 1.6:.2f}:d=1.6[m];"
       f"[j][m]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95[a]",
       "-map", "0:v", "-map", "[a]", "-c:v", "copy", "-c:a", "aac", "-b:a", "192k",
       "-movflags", "+faststart", "-t", f"{d:.3f}", salida)
    print("listo", salida, f"{d:.1f} s")


# ---------- videos ----------
COMPAS = 60.0 / 185.0 * 4      # un compás de la música de jefe (185 bpm)


def trailer():
    s, n = [], [0]

    def seg(*a, **k):
        n[0] += 1
        return s.append(segmento(os.path.join(TMP, f"tr{n[0]:02d}.mp4"), *a, **k))

    # apertura: el caos más intenso, oscuro, con el logo
    t = mejores("max5", COMPAS * 2, 1, desde=6)[0]
    n[0] += 1
    s.append(tarjeta(os.path.join(TMP, f"tr{n[0]:02d}.mp4"), logo_png("logo_tr", 900), COMPAS * 2, fondo_toma="max5", ini=t))
    # SOBREVIVE: oleadas
    t_sob = texto_png("sobrevive", ["SOBREVIVE"], alto=150)
    c2 = mejores("caos2", COMPAS, 2, desde=2)
    c4 = mejores("caos4", COMPAS, 2, desde=2)
    seg("caos2", c2[0], COMPAS, texto=t_sob)
    seg("caos4", c4[0], COMPAS)
    seg("caos2", c2[1], COMPAS / 2)
    seg("caos4", c4[1], COMPAS / 2)
    # MEJORA: elección de cartas (la toma de inicio)
    t_ev = texto_png("evoluciona", ["MEJORA. EVOLUCIONA.", "O HAZ UN PACTO"], alto=96, y=890)
    seg("max5", 16.3, COMPAS, texto=t_ev)   # recompensa de jefe con un pacto
    m2 = mejores("max2", COMPAS / 2, 2, desde=3)
    for t in m2:
        seg("max2", t, COMPAS / 2)
    # JEFES
    t_je = texto_png("jefes", ["5 JEFES"], alto=170, color=(255, 90, 90))
    j1 = mejores("jefe1", COMPAS, 1, desde=2)[0]
    seg("jefe1", j1, COMPAS, texto=t_je)
    seg("jefe3", mejores("jefe3", COMPAS, 1, desde=9)[0], COMPAS)
    seg("max4", mejores("max4", COMPAS, 1, desde=5)[0], COMPAS)
    t_f2 = texto_png("fase2", ["SE ENFURECEN"], alto=130, color=(255, 90, 90))
    seg("jefe5", mejores("jefe5", COMPAS, 1, desde=10)[0], COMPAS, texto=t_f2)
    seg("max5", mejores("max5", COMPAS / 2, 1, desde=6)[0], COMPAS / 2)
    seg("max4", mejores("max4", COMPAS / 2, 1, desde=6, separacion=3)[0], COMPAS / 2)
    # remate: el jefe explota
    seg("max5", 14.3, 1.9, zoom=1.08)
    # cierre
    n[0] += 1
    cierre = logo_png("logo_fin", 760, y=150, sub=["JUEGA GRATIS", "PC Y MÓVIL · " + URL])
    s.append(tarjeta(os.path.join(TMP, f"tr{n[0]:02d}.mp4"), cierre, COMPAS * 3, fondo_toma="caos4", ini=c4[0]))
    unir(os.path.join(SALIDA, "trailer.mp4"), s, "jefe_fase2.ogg", vol_juego=0.5)


def buscar_cartas():
    """Momento en que aparecen las cartas de mejora en la toma de inicio (más quieto y luminoso)."""
    p = intensidad(os.path.join(TOMAS, "inicio.avi"))
    # la pantalla de cartas casi no tiene movimiento: el tramo con menos cambio después de 3 s
    w = 8
    mejor = min(range(30, len(p) - w), key=lambda i: sum(p[i:i + w]))
    return max(0.0, mejor / 10.0 - 0.3)


def gameplay():
    s, n = [], [0]
    etiqueta = lambda k, l: texto_png(k, l, alto=64, y=60)

    def seg(*a, **k):
        n[0] += 1
        return s.append(segmento(os.path.join(TMP, f"gp{n[0]:02d}.mp4"), *a, **k))

    n[0] += 1
    s.append(tarjeta(os.path.join(TMP, f"gp{n[0]:02d}.mp4"), logo_png("logo_gp", 900), 2.5, fondo_toma="caos4", ini=2))
    seg("caos2", mejores("caos2", 5, 1, desde=1)[0], 5, texto=etiqueta("e1", ["OLEADAS SIN FIN"]))
    seg("inicio", buscar_cartas(), 3.2, texto=etiqueta("e2", ["ELIGE TUS MEJORAS"]))
    seg("caos4", mejores("caos4", 6, 1, desde=1)[0], 6, texto=etiqueta("e3", ["TODAS LAS ARMAS AL MÁXIMO"]))
    seg("jefe3", mejores("jefe3", 6, 1, desde=2)[0], 6, texto=etiqueta("e4", ["JEFES CON FASES"]))
    seg("max2", mejores("max2", 5, 1, desde=3)[0], 5)
    seg("max5", 9.0, 7.5, texto=etiqueta("e5", ["EL NÚCLEO DEL VACÍO"]))
    seg("max4", mejores("max4", 4, 1, desde=3)[0], 4)
    seg("max5", 14.6, 3.2)
    n[0] += 1
    cierre = logo_png("logo_fin_gp", 760, y=150, sub=["JUEGA GRATIS", URL])
    s.append(tarjeta(os.path.join(TMP, f"gp{n[0]:02d}.mp4"), cierre, 4.0, fondo_toma="caos2", ini=3))
    unir(os.path.join(SALIDA, "gameplay.mp4"), s, "sector4_space_shooter.ogg", vol_juego=0.85, vol_musica=0.7)


def vertical():
    tam = (1080, 1920)
    s, n = [], [0]
    arriba = logo_png("logo_v", 620, tam=tam, y=10)
    abajo = texto_png("abajo_v", ["JUEGA GRATIS", "PC Y MÓVIL · EN EL NAVEGADOR"], tam=tam, y=1560, alto=110)
    # capa fija: logo arriba + texto abajo
    capa = Image.open(arriba)
    capa.alpha_composite(Image.open(abajo))
    capa_ruta = os.path.join(TMP, "capa_v.png")
    capa.save(capa_ruta)

    def seg(toma, ini, dur):
        n[0] += 1
        out = os.path.join(TMP, f"v{n[0]:02d}_base.mp4")
        segmento(out, toma, ini, dur, tam=tam, vertical=True, golpe=False)
        fin = os.path.join(TMP, f"v{n[0]:02d}.mp4")
        ff("-i", out, "-loop", "1", "-t", f"{dur:.3f}", "-i", capa_ruta, "-filter_complex",
           "[0:v]fade=t=in:st=0:d=0.1:color=white[b];[b][1:v]overlay=0:0:shortest=1[v]",
           "-map", "[v]", "-map", "0:a", "-c:v", *SEG_V, "-c:a", "copy", "-t", f"{dur:.3f}", fin)
        s.append(fin)

    b = 60.0 / 185.0 * 4
    seg("max5", mejores("max5", b * 2, 1, desde=6)[0], b * 2)
    seg("caos4", mejores("caos4", b, 1, desde=2)[0], b)
    seg("max2", mejores("max2", b, 1, desde=3)[0], b)
    seg("jefe5", mejores("jefe5", b, 1, desde=10)[0], b)
    seg("caos2", mejores("caos2", b, 1, desde=2)[0], b)
    seg("max4", mejores("max4", b * 2, 1, desde=4)[0], b * 2)
    seg("caos4", mejores("caos4", b, 2, desde=2, separacion=4)[1], b)
    seg("max5", 14.3, 1.9)
    seg("jefe3", mejores("jefe3", b * 2, 1, desde=9)[0], b * 2)
    unir(os.path.join(SALIDA, "vertical.mp4"), s, "jefe_fase2.ogg", vol_juego=0.5)


if __name__ == "__main__":
    que = sys.argv[3:] or ["trailer", "gameplay", "vertical"]
    for q in que:
        globals()[q]()
