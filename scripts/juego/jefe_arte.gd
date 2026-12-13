class_name JefeArte
## Jefes en pixel art 100 % procedural, con piezas animadas.
##
## Cada jefe se pinta en un lienzo de "píxeles de arte" (1 = PX píxeles de textura) con
## reglas de pixel art: luz única arriba a la izquierda, rampas de 5 tonos con cambio de
## matiz (sombras hacia violeta, luces hacia amarillo), sombreado por volumen (no de
## almohada), sombra proyectada entre piezas, líneas de panel, remaches, rejillas y
## contorno selectivo. Luego se amplía x PX sin suavizar: mismo tamaño que el pixel art
## anterior, así las bocas de Datos.JEFES siguen cayendo en su sitio.
##
## Además de la textura base (y la de fase 2, con blindaje reventado) cada jefe tiene piezas
## que se animan en tiempo real: torretas que apuntan al jugador, alas que baten, un aro de
## púas que gira, motores con llama, luces que laten en secuencia y humo en los boquetes.
## Se registran en Datos._cache_tex como "jefe://<id>" y "jefe://<id>/2".

const PX := 4
const LUZ := Vector3(-0.5, -0.62, 0.6)
const CONTORNO := Color("0b0714")

static var _artes := {}   ## id -> Dictionary con las piezas (ver construir)

# =====================================================================
# Lienzo y pinceles
# =====================================================================
class Lienzo:
	var w: int
	var h: int
	var img: Image
	var ocupado: PackedByteArray
	var cx: float
	var cy: float

	func _init(ancho: int, alto: int) -> void:
		w = ancho
		h = alto
		img = Image.create(w, h, false, Image.FORMAT_RGBA8)
		ocupado = PackedByteArray()
		ocupado.resize(w * h)
		cx = w / 2.0
		cy = h / 2.0

	func dentro(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < w and y < h

	func hay(x: int, y: int) -> bool:
		return dentro(x, y) and ocupado[y * w + x] == 1

	func pon(x: int, y: int, c: Color) -> void:
		if not dentro(x, y):
			return
		if c.a < 1.0 and ocupado[y * w + x] == 1:
			c = img.get_pixel(x, y).blend(c)
		img.set_pixel(x, y, c)
		ocupado[y * w + x] = 1

	func rel(x: int, y: int) -> Vector2:
		return Vector2(x + 0.5 - cx, y + 0.5 - cy)

	func pixel(p: Vector2) -> Vector2i:
		return Vector2i(floori(p.x + cx), floori(p.y + cy))

static func _hash(x: int, y: int) -> float:
	return fposmod(sin(x * 12.9898 + y * 78.233) * 43758.5453, 1.0)

const BAYER := [0.0, 0.5, 0.75, 0.25]

static func _bayer(x: int, y: int) -> float:
	return BAYER[(y % 2) * 2 + (x % 2)] - 0.375

## 5 tonos de oscuro a claro. Las sombras giran el matiz hacia violeta y las luces hacia
## amarillo (así el volumen no se ve "sucio").
static func rampa(hex: String) -> Array:
	var b := Color(hex)
	var out := []
	for i in 5:
		var t := (i - 2) / 2.0
		var h := b.h
		var s := b.s
		var v := b.v
		if t < 0:
			h = _hacia(h, 0.72, 0.14 * -t)
			s = clampf(s + 0.12 * -t, 0, 1)
			v = v * (1.0 + t * 0.66)
		elif t > 0:
			h = _hacia(h, 0.14, 0.1 * t)
			s = clampf(s * (1.0 - 0.4 * t), 0, 1)
			v = minf(1.0, v * (1.0 + 0.5 * t)) if v < 0.95 else 1.0
			if t >= 1.0:
				v = minf(1.0, v + 0.12)
		out.append(Color.from_hsv(h, s, v))
	return out

static func _hacia(h: float, objetivo: float, k: float) -> float:
	return fposmod(rad_to_deg(lerp_angle(h * TAU, objetivo * TAU, k)) / 360.0, 1.0)

static func _brillante(hex: String) -> Array:
	## rampa de material que emite luz (no se oscurece tanto)
	var c := Color(hex)
	return [c.darkened(0.45), c.darkened(0.2), c, c.lightened(0.35), c.lightened(0.7)]

## Polígono relleno con sombreado por volumen: los bordes del lado de la luz se aclaran,
## los del lado contrario se oscurecen; dentro, ruido de desgaste suave.
static func forma(L: Lienzo, poly: PackedVector2Array, ram: Array, desgaste := 0.015) -> void:
	var r := _caja(poly, L)
	var m := PackedByteArray()
	m.resize(r.size.x * r.size.y)
	for y in r.size.y:
		for x in r.size.x:
			if Geometry2D.is_point_in_polygon(L.rel(r.position.x + x, r.position.y + y), poly):
				m[y * r.size.x + x] = 1
	_sombra_proyectada(L, m, r)
	for y in r.size.y:
		for x in r.size.x:
			if m[y * r.size.x + x] == 0:
				continue
			var px := r.position.x + x
			var py := r.position.y + y
			var dl := mini(_pasos(m, r.size, x, y, -1, 0), mini(_pasos(m, r.size, x, y, 0, -1), _pasos(m, r.size, x, y, -1, -1)))
			var ds := mini(_pasos(m, r.size, x, y, 1, 0), mini(_pasos(m, r.size, x, y, 0, 1), _pasos(m, r.size, x, y, 1, 1)))
			var t := 2
			if dl == 1:
				t = 4
			elif dl == 2 or (dl == 3 and (px + py) % 2 == 0):
				t = 3
			if ds == 1:
				t = 0
			elif ds == 2 or (ds == 3 and (px + py) % 2 == 0):
				t = mini(t, 1)
			if t == 2 and _hash(px, py) < desgaste:
				t = 1
			L.pon(px, py, ram[t])

static func _caja(poly: PackedVector2Array, L: Lienzo) -> Rect2i:
	var a := Vector2(1e9, 1e9)
	var b := Vector2(-1e9, -1e9)
	for p in poly:
		a = a.min(p)
		b = b.max(p)
	var p0 := L.pixel(a) - Vector2i(1, 1)
	var p1 := L.pixel(b) + Vector2i(2, 2)
	p0 = p0.clamp(Vector2i.ZERO, Vector2i(L.w, L.h))
	p1 = p1.clamp(Vector2i.ZERO, Vector2i(L.w, L.h))
	return Rect2i(p0, p1 - p0)

static func _pasos(m: PackedByteArray, tam: Vector2i, x: int, y: int, dx: int, dy: int) -> int:
	for k in range(1, 5):
		var nx := x + dx * k
		var ny := y + dy * k
		if nx < 0 or ny < 0 or nx >= tam.x or ny >= tam.y or m[ny * tam.x + nx] == 0:
			return k
	return 5

## Sombra que la pieza nueva arroja sobre lo que ya había debajo (abajo a la derecha).
static func _sombra_proyectada(L: Lienzo, m: PackedByteArray, r: Rect2i) -> void:
	for y in r.size.y:
		for x in r.size.x:
			if m[y * r.size.x + x] == 0:
				continue
			for k: Vector2i in [Vector2i(1, 1), Vector2i(2, 2)]:
				var px := r.position.x + x + k.x
				var py := r.position.y + y + k.y
				var lx := x + k.x
				var ly := y + k.y
				var propia := lx < r.size.x and ly < r.size.y and m[ly * r.size.x + lx] == 1
				if not propia and L.hay(px, py):
					L.img.set_pixel(px, py, L.img.get_pixel(px, py).darkened(0.32))

## Esfera o elipsoide con luz real (lambert + brillo especular) y bandas con trama.
static func esfera(L: Lienzo, c: Vector2, rx: float, ry: float, ram: Array, sombra := true) -> void:
	var sol := LUZ.normalized()
	var p0 := L.pixel(c - Vector2(rx, ry)) - Vector2i(1, 1)
	var p1 := L.pixel(c + Vector2(rx, ry)) + Vector2i(1, 1)
	if sombra:
		var m := PackedByteArray()
		var r := Rect2i(p0, p1 - p0)
		m.resize(maxi(0, r.size.x * r.size.y))
		for y in r.size.y:
			for x in r.size.x:
				var q := (L.rel(r.position.x + x, r.position.y + y) - c) / Vector2(rx, ry)
				if q.length_squared() <= 1.0:
					m[y * r.size.x + x] = 1
		_sombra_proyectada(L, m, r)
	for py in range(p0.y, p1.y + 1):
		for px in range(p0.x, p1.x + 1):
			var q := (L.rel(px, py) - c) / Vector2(rx, ry)
			var d2 := q.length_squared()
			if d2 > 1.0:
				continue
			var n := Vector3(q.x, q.y, sqrt(1.0 - d2))
			var l := n.dot(sol)
			var t := clampi(int(floor((l * 0.5 + 0.5) * 5.0 + _bayer(px, py) * 0.9)), 0, 4)
			if d2 > 0.82 and l < 0.2:
				t = 0
			var col: Color = ram[t]
			if l > 0.93:
				col = col.lightened(0.45)
			L.pon(px, py, col)

## Toro visto desde arriba (aro grueso con volumen).
static func toro(L: Lienzo, c: Vector2, radio: float, grosor: float, ram: Array) -> void:
	var sol := LUZ.normalized()
	var e := radio + grosor + 1.0
	var p0 := L.pixel(c - Vector2(e, e))
	var p1 := L.pixel(c + Vector2(e, e))
	for py in range(p0.y, p1.y + 1):
		for px in range(p0.x, p1.x + 1):
			var v := L.rel(px, py) - c
			var d := v.length()
			var u := (d - radio) / grosor
			if absf(u) > 1.0 or d < 0.001:
				continue
			var rad := v / d
			var n := Vector3(rad.x * u, rad.y * u, sqrt(1.0 - u * u))
			var l := n.dot(sol)
			var t := clampi(int(floor((l * 0.5 + 0.5) * 5.0 + _bayer(px, py) * 0.9)), 0, 4)
			if absf(u) > 0.86 and l < 0.25:
				t = 0
			L.pon(px, py, ram[t])

## Luz emisiva: centro blanco, color saturado y engaste oscuro.
static func luz(L: Lienzo, c: Vector2, r: float, color: Color) -> void:
	esfera(L, c, r + 1.2, r + 1.2, rampa("2a2333"), false)
	var p0 := L.pixel(c - Vector2(r, r))
	var p1 := L.pixel(c + Vector2(r, r))
	for py in range(p0.y, p1.y + 1):
		for px in range(p0.x, p1.x + 1):
			var d := (L.rel(px, py) - c).length() / r
			if d > 1.0:
				continue
			var k := 1.0 - d
			var col := color.darkened(0.25).lerp(color, minf(1.0, k * 2.0)).lerp(Color(1, 1, 0.95), k * k * 1.3)
			L.pon(px, py, col)
	L.pon(L.pixel(c + Vector2(-r * 0.4, -r * 0.4)).x, L.pixel(c + Vector2(-r * 0.4, -r * 0.4)).y, Color.WHITE)

static func linea(L: Lienzo, a: Vector2, b: Vector2, col: Color, solo_ocupado := true) -> void:
	var n := int(ceil(maxf(absf(b.x - a.x), absf(b.y - a.y)))) + 1
	for i in n:
		var p := L.pixel(a.lerp(b, float(i) / maxf(1.0, n - 1)))
		if not solo_ocupado or L.hay(p.x, p.y):
			L.pon(p.x, p.y, col)

## Junta de panel: línea oscura con un hilo de luz justo debajo (relieve hundido).
static func junta(L: Lienzo, a: Vector2, b: Vector2, ram: Array) -> void:
	linea(L, a, b, ram[0].lerp(ram[1], 0.4))
	linea(L, a + Vector2(0.4, 1), b + Vector2(0.4, 1), ram[3])

static func remaches(L: Lienzo, pts: Array, ram: Array) -> void:
	for p in pts:
		var q := L.pixel(p)
		if L.hay(q.x, q.y):
			L.pon(q.x, q.y, ram[4])
			L.pon(q.x + 1, q.y + 1, ram[0])

## Rejilla de ventilación: ranuras oscuras con borde claro.
static func rejilla(L: Lienzo, r: Rect2, ram: Array, vertical := false) -> void:
	var n := int(r.size.y if not vertical else r.size.x)
	for i in n:
		if i % 2 == 0:
			if vertical:
				linea(L, r.position + Vector2(i, 0), r.position + Vector2(i, r.size.y), ram[0])
			else:
				linea(L, r.position + Vector2(0, i), r.position + Vector2(r.size.x, i), ram[0])
		else:
			if vertical:
				linea(L, r.position + Vector2(i, 0), r.position + Vector2(i, r.size.y), ram[3])
			else:
				linea(L, r.position + Vector2(0, i), r.position + Vector2(r.size.x, i), ram[2])

## Contorno exterior de 1 px; en el lado iluminado se tiñe un poco del color vecino.
static func contorno(L: Lienzo) -> void:
	var pon := []
	for y in L.h:
		for x in L.w:
			if L.hay(x, y):
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if L.hay(x + d.x, y + d.y):
					var col := CONTORNO
					if d.x > 0 or d.y > 0:   # vacío arriba/izquierda de la pieza: lado de la luz
						col = CONTORNO.lerp(L.img.get_pixel(x + d.x, y + d.y), 0.3)
					pon.append([x, y, col])
					break
	for p in pon:
		L.pon(p[0], p[1], p[2])

## Simétrico: medio contorno (x >= 0, de arriba abajo) -> polígono completo.
static func sim(medio: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in medio:
		out.append(Vector2(p[0], p[1]))
	for i in range(medio.size() - 1, -1, -1):
		if medio[i][0] != 0:
			out.append(Vector2(-medio[i][0], medio[i][1]))
	return out

static func pol(pts: Array, espejo := 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(Vector2(p[0] * espejo, p[1]))
	return out

static func ambos(f: Callable) -> void:
	f.call(1.0)
	f.call(-1.0)

static func _textura(L: Lienzo) -> ImageTexture:
	var img: Image = L.img.duplicate()
	img.resize(L.w * PX, L.h * PX, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)

## Fase 2: boquetes con el interior al rojo, grietas y chamuscado.
static func _danar(L: Lienzo, puntos: Array, semilla: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = semilla
	for c: Vector2 in puntos:
		var r := rng.randf_range(3.5, 6.0)
		var p0 := L.pixel(c - Vector2(r + 3, r + 3))
		var p1 := L.pixel(c + Vector2(r + 3, r + 3))
		for py in range(p0.y, p1.y + 1):
			for px in range(p0.x, p1.x + 1):
				if not L.hay(px, py):
					continue
				var d := (L.rel(px, py) - c).length() + _hash(px, py) * 1.2
				if d < r - 1.0:
					var abajo := (L.rel(px, py) - c).y > 0
					L.img.set_pixel(px, py, Color("ff8a3d") if abajo and d > r - 2.2 else Color("140a10"))
				elif d < r:
					L.img.set_pixel(px, py, Color("ffd27a") if (L.rel(px, py) - c).y > 0 else Color("2a1418"))
				elif d < r + 3.0 and _hash(px + 7, py) < 0.55:
					L.img.set_pixel(px, py, L.img.get_pixel(px, py).darkened(0.4))
		# grietas
		for k in 2:
			var p := c
			var dir := Vector2.from_angle(rng.randf() * TAU)
			for s in rng.randi_range(5, 9):
				p += dir
				dir = dir.rotated(rng.randf_range(-0.6, 0.6))
				var q := L.pixel(p)
				if L.hay(q.x, q.y):
					L.img.set_pixel(q.x, q.y, Color("1a0f16"))

# =====================================================================
# Acceso
# =====================================================================
## Construye (una vez) el jefe y registra sus texturas. Devuelve la ruta de la base.
static func registrar(id: String) -> String:
	if not _artes.has(id):
		var f := "_" + id
		if not has_method_static(f):
			return ""
		_artes[id] = call_static(f)
		Datos._cache_tex["jefe://" + id] = _artes[id].base
		Datos._cache_tex["jefe://%s/2" % id] = _artes[id].base2
	return "jefe://" + id

static func has_method_static(f: String) -> bool:
	return f in ["_centinela", "_mecanico", "_colmena", "_overlord", "_vacio"]

static func call_static(f: String) -> Dictionary:
	match f:
		"_centinela": return _centinela()
		"_mecanico": return _mecanico()
		"_colmena": return _colmena()
		"_overlord": return _overlord()
		"_vacio": return _vacio()
	return {}

static func arte(id: String) -> Dictionary:
	return _artes.get(id, {})

## Arte: base, base2, torretas [{pos, tex, pivote}], alas [{tex, pivote, pos, amp, vel, fase}],
## giros [{tex, vel}], motores [{pos, dir, ancho, largo, color}], luces [{pos, r, color, fase}],
## nucleo {pos, r, color}, humo [pos] — todo en píxeles de textura relativos al centro.
static func _nuevo(L: Lienzo) -> Dictionary:
	return {"L": L, "torretas": [], "alas": [], "giros": [], "motores": [], "luces": [], "humo": [], "nucleo": {}}

static func _cerrar(A: Dictionary, danos: Array, semilla: int) -> Dictionary:
	var L: Lienzo = A.L
	contorno(L)
	A.base = _textura(L)
	_danar(L, danos, semilla)
	A.base2 = _textura(L)
	A.humo = danos.map(func(p): return p * PX)
	A.erase("L")
	return A

static func _torreta(A: Dictionary, pos: Vector2, ram: Array, largo: float, canones := 2, punta := Color("ff9a3c")) -> void:
	var L: Lienzo = A.L
	esfera(L, pos, 5.5, 5.5, ram)
	toro(L, pos, 5.5, 1.0, rampa("2a2333"))
	# cañón aparte (gira): apunta hacia +y, pivote arriba
	var C := Lienzo.new(11, int(largo) + 6)
	var ramc := rampa("5a6070")
	var cx := 0.0
	for i in canones:
		var x := (i - (canones - 1) / 2.0) * 3.2
		forma(C, pol([[x - 1.2, -C.cy + 2], [x + 1.2, -C.cy + 2], [x + 1.2, C.cy - 2], [x - 1.2, C.cy - 2]]), ramc, 0.0)
		forma(C, pol([[x - 1.6, C.cy - 4], [x + 1.6, C.cy - 4], [x + 1.6, C.cy - 1.5], [x - 1.6, C.cy - 1.5]]), _brillante(punta.to_html(false)), 0.0)
	esfera(C, Vector2(cx, -C.cy + 3.5), 3.5, 3.0, ram)
	contorno(C)
	A.torretas.append({"pos": pos * PX, "tex": _textura(C), "pivote": Vector2(C.w * 0.5, 3.5) * PX})

static func _motor(A: Dictionary, pos: Vector2, dir: Vector2, ancho: float, largo: float, color: String) -> void:
	A.motores.append({"pos": pos * PX, "dir": dir, "ancho": ancho * PX, "largo": largo * PX, "color": Color(color)})

static func _luz(A: Dictionary, pos: Vector2, r: float, color: String, fase := 0.0) -> void:
	luz(A.L, pos, r, Color(color))
	A.luces.append({"pos": pos * PX, "r": r * PX, "color": Color(color), "fase": fase})

# =====================================================================
# Los cinco jefes (coordenadas en píxeles de arte, centro = 0,0; el frente mira abajo)
# =====================================================================
static func _centinela() -> Dictionary:
	var L := Lienzo.new(170, 110)
	var A := _nuevo(L)
	var acero := rampa("56708e")
	var claro := rampa("8fa6bf")
	var oscuro := rampa("33384a")
	var naranja := "ff9a3c"
	# patas-cañón y brazos (debajo de todo)
	ambos(func(l):
		forma(L, pol([[44, 28], [56, 28], [56, 44], [44, 44]], l), oscuro)
		forma(L, pol([[28, -6], [48, -8], [48, 12], [28, 10]], l), oscuro)
		rejilla(L, Rect2(Vector2(31 if l > 0 else -46, -4), Vector2(14, 12)), oscuro, true))
	# cápsulas laterales
	ambos(func(l):
		var p := pol([[48, -26], [74, -26], [81, -17], [81, 27], [73, 35], [51, 35], [45, 27], [45, -17]], l)
		forma(L, p, acero)
		forma(L, pol([[52, -22], [70, -22], [75, -15], [75, 2], [52, 2]], l), claro)
		forma(L, pol([[46, -14], [80, -14], [80, -9], [46, -9]], l), _brillante(naranja), 0.0)
		for y in [8, 15, 22]:
			junta(L, Vector2(48 * l, y), Vector2(78 * l, y), acero)
		remaches(L, [Vector2(49 * l, -20), Vector2(77 * l, -20), Vector2(49 * l, 31), Vector2(77 * l, 31)], acero)
		rejilla(L, Rect2(Vector2(54 if l > 0 else -68, 20), Vector2(14, 8)), acero))
	# casco central
	var casco := sim([[0, -50], [20, -50], [33, -38], [35, 26], [24, 41], [0, 44]])
	forma(L, casco, acero)
	forma(L, sim([[0, -44], [15, -44], [25, -33], [25, -8], [0, -4]]), claro)
	forma(L, sim([[0, 9], [22, 9], [27, 25], [18, 35], [0, 37]]), claro)
	for y in [-24, -14]:
		junta(L, Vector2(-24, y), Vector2(24, y), claro)
	junta(L, Vector2(0, -43), Vector2(0, -5), claro)
	rejilla(L, Rect2(Vector2(-9, 26), Vector2(18, 7)), claro)
	remaches(L, [Vector2(-30, -30), Vector2(30, -30), Vector2(-31, 18), Vector2(31, 18), Vector2(-20, -46), Vector2(20, -46)], acero)
	# cuernos y ojo
	ambos(func(l): forma(L, pol([[12, -44], [28, -56], [32, -53], [20, -40]], l), oscuro))
	_luz(A, Vector2(0, -40), 3.5, naranja, 0.5)
	# núcleo con aro
	toro(L, Vector2(0.5, 3.5), 11.5, 2.5, oscuro)
	luz(L, Vector2(0.5, 3.5), 8.5, Color(naranja))
	A.nucleo = {"pos": Vector2(0.5, 3.5) * PX, "r": 9.0 * PX, "color": Color(naranja)}
	ambos(func(l): _luz(A, Vector2(78.5 * l, 4.5), 2.2, naranja, 0.25 if l > 0 else 0.75))
	_torreta(A, Vector2(-50.5, 44.5), oscuro, 10, 1, Color(naranja))
	_torreta(A, Vector2(50.5, 44.5), oscuro, 10, 1, Color(naranja))
	ambos(func(l): _motor(A, Vector2(14 * l, -51), Vector2(0, -1), 5, 9, "ffb45a"))
	return _cerrar(A, [Vector2(-14, -28), Vector2(18, 20), Vector2(-60, 10), Vector2(64, -6)], 11)

static func _mecanico() -> Dictionary:
	var L := Lienzo.new(183, 67)
	var A := _nuevo(L)
	var acero := rampa("4a5a8e")
	var claro := rampa("a9b6d6")
	var oscuro := rampa("2c3044")
	var rosa := "ff5c79"
	ambos(func(l):
		# góndolas de los motores de ala (debajo)
		forma(L, pol([[68, -16], [80, -16], [81, 18], [67, 18]], l), oscuro)
		for y in [-10, -4, 10]:
			junta(L, Vector2(68 * l, y), Vector2(80 * l, y), oscuro)
		# ala en dos capas
		forma(L, pol([[12, -14], [50, -18], [82, -12], [91, -2], [86, 10], [50, 12], [12, 15]], l), acero)
		forma(L, pol([[14, -10], [50, -14], [78, -9], [72, 1], [48, 4], [14, 6]], l), claro)
		forma(L, pol([[46, -15], [52, -15], [52, 11], [46, 11]], l), _brillante(rosa), 0.0)
		for x in [30, 64]:
			junta(L, Vector2(x * l, -12), Vector2(x * l, 11), acero)
		remaches(L, [Vector2(20 * l, -9), Vector2(40 * l, -11), Vector2(60 * l, -10), Vector2(84 * l, -3)], acero)
		_luz(A, Vector2(88 * l, 2), 1.5, rosa, 0.3 if l > 0 else 0.8)
		# antenas
		forma(L, pol([[11, -33], [13, -33], [13, -22], [11, -22]], l), oscuro, 0.0))
	var casco := sim([[0, -33], [10, -31], [19, -18], [23, 0], [19, 22], [10, 30], [0, 33]])
	forma(L, casco, acero)
	forma(L, sim([[0, -26], [9, -24], [14, -12], [14, 14], [0, 18]]), claro)
	esfera(L, Vector2(0, -15), 5.5, 8.0, rampa("2e5a9a"))
	rejilla(L, Rect2(Vector2(-7, 20), Vector2(14, 7)), acero)
	junta(L, Vector2(-17, 0), Vector2(17, 0), acero)
	toro(L, Vector2(0, 2.5), 8.0, 1.8, oscuro)
	luz(L, Vector2(0, 2.5), 6.0, Color(rosa))
	A.nucleo = {"pos": Vector2(0, 2.5) * PX, "r": 7.0 * PX, "color": Color(rosa)}
	ambos(func(l): _luz(A, Vector2(12 * l, -33), 1.6, rosa, 0.1 if l > 0 else 0.6))
	_torreta(A, Vector2(-25, -6.75), oscuro, 13, 2, Color(rosa))
	_torreta(A, Vector2(25, -6.75), oscuro, 13, 2, Color(rosa))
	ambos(func(l): _motor(A, Vector2(73.5 * l, 18), Vector2(0, 1), 8, 12, "ff7aa0"))
	_motor(A, Vector2(0, 33), Vector2(0, 1), 7, 9, "ff7aa0")
	return _cerrar(A, [Vector2(-38, -4), Vector2(56, 2), Vector2(8, -22), Vector2(-74, -6)], 22)

static func _colmena() -> Dictionary:
	var L := Lienzo.new(180, 124)
	var A := _nuevo(L)
	var quitina := rampa("6a46a0")
	var oscuro := rampa("2e2040")
	var verde := "7dff6a"
	# alas: piezas aparte que baten (detrás del cuerpo)
	for ala in [[[10, -16], [40, -42], [80, -48], [88, -34], [70, -22], [14, -8]], [[10, -2], [54, 4], [82, 22], [72, 32], [40, 24], [10, 8]]]:
		var W := Lienzo.new(180, 124)
		var mem := rampa("c4b8f0")
		for i in mem.size():
			mem[i] = Color(mem[i], 0.78)
		forma(W, pol(ala), mem, 0.0)
		var raiz := Vector2(ala[0][0], ala[0][1])
		# venas principales y celdas (como un ala de insecto)
		for k in range(2, ala.size() - 1):
			var punta := Vector2(ala[k][0], ala[k][1]) * 0.92 + raiz * 0.08
			linea(W, raiz, punta, oscuro[1])
			for f in [0.35, 0.6, 0.82]:
				var q := raiz.lerp(punta, f)
				var sig := raiz.lerp(Vector2(ala[k + 1][0], ala[k + 1][1]) * 0.92 + raiz * 0.08, f)
				linea(W, q, sig, Color(oscuro[2], 0.8))
		# brillo iridiscente en el borde de ataque
		linea(W, raiz + Vector2(1, -1), Vector2(ala[1][0], ala[1][1]) + Vector2(0, 1), Color("e8fff4"))
		contorno(W)
		var tex := _textura(W)
		for l in [1.0, -1.0]:
			A.alas.append({"tex": tex, "espejo": l, "pivote": raiz * PX * Vector2(l, 1), "amp": 0.16 if raiz.y < -5 else 0.12, "vel": 9.0, "fase": 0.0 if raiz.y < -5 else 0.9})
	# patas (debajo)
	ambos(func(l):
		for p: Array in [[[12, 4], [30, 16], [38, 34]], [[12, 12], [26, 30], [28, 50]], [[10, 18], [18, 38], [12, 58]]]:
			for k in 2:
				var a := Vector2(p[k][0] * l, p[k][1])
				var b := Vector2(p[k + 1][0] * l, p[k + 1][1])
				var n := (b - a).orthogonal().normalized() * 1.4
				forma(L, PackedVector2Array([a + n, b + n * 0.6, b - n * 0.6, a - n]), oscuro, 0.0)
		# aguijones
		forma(L, pol([[10, 40], [16, 42], [21, 56], [19.5, 60], [14, 50]], l), oscuro))
	# abdomen por segmentos (de atrás hacia delante para que se solapen bien)
	for s in [[46, 8, 6], [37, 11, 7], [27, 13, 8], [15, 14, 9]]:
		esfera(L, Vector2(0, s[0]), s[1], s[2], quitina)
		junta(L, Vector2(-s[1] * 0.8, s[0] + s[2] * 0.55), Vector2(s[1] * 0.8, s[0] + s[2] * 0.55), quitina)
	esfera(L, Vector2(0, -6), 19, 18, quitina)
	esfera(L, Vector2(0, -37), 16, 14, quitina)
	# mandíbulas
	ambos(func(l): forma(L, pol([[3, -51], [9, -56], [8, -47], [4, -45]], l), oscuro))
	_luz(A, Vector2(8, -40), 3.0, verde, 0.2)
	_luz(A, Vector2(-8, -40), 3.0, verde, 0.7)
	ambos(func(l): _luz(A, Vector2(6.5 * l, 21), 2.4, verde, 0.4 if l > 0 else 0.9))
	ambos(func(l): _luz(A, Vector2(19.5 * l, 53.5), 1.8, verde, 0.5))
	toro(L, Vector2(0.5, -6.5), 8.0, 2.0, oscuro)
	luz(L, Vector2(0.5, -6.5), 6.0, Color(verde))
	A.nucleo = {"pos": Vector2(0.5, -6.5) * PX, "r": 7.0 * PX, "color": Color(verde)}
	return _cerrar(A, [Vector2(-10, -14), Vector2(8, 30), Vector2(6, -40)], 33)

static func _overlord() -> Dictionary:
	var L := Lienzo.new(236, 74)
	var A := _nuevo(L)
	var casco_r := rampa("4a3478")
	var claro := rampa("9a86c8")
	var oscuro := rampa("261c38")
	var rojo := "ff3d5a"
	ambos(func(l):
		forma(L, pol([[16, -16], [60, -23], [100, -13], [118, 2], [104, 10], [60, 8], [16, 15]], l), casco_r)
		forma(L, pol([[18, -12], [60, -18], [94, -9], [88, 0], [60, 2], [18, 6]], l), claro)
		forma(L, pol([[24, 3], [104, 3], [104, 7], [24, 8]], l), _brillante(rojo), 0.0)
		for x in [38, 58, 78]:
			junta(L, Vector2(x * l, -16), Vector2((x + 4) * l, 8), casco_r)
		remaches(L, [Vector2(30 * l, -12), Vector2(70 * l, -15), Vector2(100 * l, -6)], casco_r)
		# púas de la cresta
		forma(L, pol([[72, -16], [82, -30], [86, -28], [80, -15]], l), oscuro)
		# cañones pesados (fijos)
		forma(L, pol([[25, 6], [34, 6], [34, 30], [25, 30]], l), oscuro)
		rejilla(L, Rect2(Vector2(26 if l > 0 else -33, 10), Vector2(7, 12)), oscuro)
		_luz(A, Vector2(29.5 * l, 28), 2.6, rojo, 0.1 if l > 0 else 0.6)
		_luz(A, Vector2(57 * l, 0), 2.0, rojo, 0.3 if l > 0 else 0.8)
		esfera(L, Vector2(92 * l, -0.5), 7.0, 6.0, casco_r)
		_luz(A, Vector2(92 * l, -0.5), 3.6, rojo, 0.45)
		_motor(A, Vector2(14 * l, -36), Vector2(0, -1), 6, 10, "ff6a7a"))
	forma(L, sim([[0, -37], [10, -34], [24, -20], [28, 0], [24, 22], [12, 34], [0, 37]]), casco_r)
	forma(L, sim([[0, -31], [8, -28], [15, -14], [15, 12], [0, 22]]), claro)
	ambos(func(l): forma(L, pol([[6, -34], [10, -44], [12, -42], [10, -32]], l), oscuro))
	junta(L, Vector2(0, -30), Vector2(0, -12), claro)
	rejilla(L, Rect2(Vector2(-8, 22), Vector2(16, 8)), casco_r)
	toro(L, Vector2(0, 0.5), 9.5, 2.2, oscuro)
	luz(L, Vector2(0, 0.5), 7.0, Color(rojo))
	A.nucleo = {"pos": Vector2(0, 0.5) * PX, "r": 8.0 * PX, "color": Color(rojo)}
	return _cerrar(A, [Vector2(-46, -6), Vector2(70, -4), Vector2(10, -22), Vector2(-96, 4)], 44)

static func _vacio() -> Dictionary:
	var L := Lienzo.new(150, 150)
	var A := _nuevo(L)
	var piedra := rampa("4a2a62")
	var oscuro := rampa("1e1230")
	var rosa := "ff4ab8"
	# aro de púas aparte (gira despacio)
	var P := Lienzo.new(150, 150)
	for k in 8:
		var a := TAU * k / 8.0 - PI / 2.0
		var d := Vector2.from_angle(a)
		var n := d.orthogonal()
		forma(P, PackedVector2Array([d * 58 + n * 7, d * 75, d * 58 - n * 7]), oscuro)
		forma(P, PackedVector2Array([d * 58 + n * 3, d * 70, d * 58]), rampa("5a3a78"), 0.0)
	contorno(P)
	A.giros.append({"tex": _textura(P), "vel": 0.25})
	# disco del vacío: remolino oscuro con estrellas
	for py in L.h:
		for px in L.w:
			var v := L.rel(px, py)
			var d := v.length()
			if d > 48.0:
				continue
			var ang := v.angle() + d * 0.09
			var s := 0.5 + 0.5 * sin(ang * 3.0)
			var col := Color("0c0614").lerp(Color("3a1048"), s * (1.0 - d / 48.0) * 0.9)
			if _hash(px, py) < 0.012:
				col = Color("f0c8ff")
			L.pon(px, py, col)
	toro(L, Vector2.ZERO, 54, 8.5, piedra)
	for k in 16:
		var a := TAU * k / 16.0
		junta(L, Vector2.from_angle(a) * 47, Vector2.from_angle(a) * 61, piedra)
	toro(L, Vector2(-0.5, -0.5), 16, 3.5, piedra)
	luz(L, Vector2(-0.5, -0.5), 9.0, Color(rosa))
	A.nucleo = {"pos": Vector2(-0.5, -0.5) * PX, "r": 10.0 * PX, "color": Color(rosa)}
	for k in 8:
		var a := TAU * k / 8.0 + PI / 8.0
		_luz(A, Vector2.from_angle(a) * 54, 2.0, rosa, k / 8.0)
	ambos(func(l):
		_luz(A, Vector2(57.5 * l, -0.5), 4.0, rosa, 0.0)
		_luz(A, Vector2(55.5 * l, 32), 2.8, rosa, 0.5))
	return _cerrar(A, [Vector2(-38, -34), Vector2(40, 30), Vector2(-20, 50)], 55)

# =====================================================================
# Animación en tiempo real (se llama desde Dibujo._jefe)
# =====================================================================
## detras = alas y llamas (antes del cuerpo); delante = torretas, luces y núcleo.
static func dibujar(ci: CanvasItem, j, e, pos: Vector2, tinte: Color, detras: bool) -> void:
	var A := arte(String(e.def.id))
	if A.is_empty():
		return
	var t: float = j.reloj
	var base := Transform2D(e.inclinacion, Vector2(e.escala, e.escala), 0.0, pos)
	var furia := 1.5 if e.fase_jefe == 2 else 1.0
	if detras:
		for a in A.alas:
			var giro: float = sin(t * a.vel * furia + a.fase) * a.amp * a.espejo
			# gira alrededor de la raíz; el ala izquierda es la derecha en espejo
			var xf := base * Transform2D(giro, a.pivote) * Transform2D(0.0, -a.pivote) * Transform2D(0.0, Vector2(a.espejo, 1), 0.0, Vector2.ZERO)
			ci.draw_set_transform_matrix(xf)
			var tex: Texture2D = a.tex
			ci.draw_texture(tex, -tex.get_size() * 0.5, tinte)
		for m in A.motores:
			ci.draw_set_transform_matrix(base)
			_llama(ci, m, t, furia, tinte.a)
		for g in A.giros:
			var tex: Texture2D = g.tex
			ci.draw_set_transform_matrix(base * Transform2D(t * g.vel * furia, Vector2.ZERO))
			ci.draw_texture(tex, -tex.get_size() * 0.5, tinte)
	else:
		ci.draw_set_transform_matrix(base)
		var n: Dictionary = A.nucleo
		if not n.is_empty():
			var late := 0.5 + 0.5 * sin(t * 3.0 * furia)
			ci.draw_texture_rect(Datos.tex_brillo, Rect2(n.pos - Vector2.ONE * n.r * 2.2, Vector2.ONE * n.r * 4.4), false, Color(n.color, (0.25 + 0.3 * late) * tinte.a))
		for l in A.luces:
			var k := fposmod(t * 0.9 * furia - l.fase, 1.0)
			var brillo := maxf(0.0, 1.0 - k * 3.0)
			if brillo > 0.0:
				ci.draw_texture_rect(Datos.tex_brillo, Rect2(l.pos - Vector2.ONE * l.r * 3.0, Vector2.ONE * l.r * 6.0), false, Color(l.color, brillo * 0.7 * tinte.a))
		var objetivo: Vector2 = j.N.pos
		for tr in A.torretas:
			var mundo: Vector2 = base * tr.pos
			var ang: float = (objetivo - mundo).angle() - e.inclinacion - PI / 2.0
			ci.draw_set_transform_matrix(base * Transform2D(ang, tr.pos))
			var tex: Texture2D = tr.tex
			ci.draw_texture(tex, -tr.pivote, tinte)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func _llama(ci: CanvasItem, m: Dictionary, t: float, furia: float, alfa: float) -> void:
	var dir: Vector2 = m.dir
	var lado := dir.orthogonal()
	var p: Vector2 = m.pos
	var parpadeo := 0.8 + 0.2 * sin(t * 37.0 + p.x) + 0.1 * sin(t * 23.0)
	var largo: float = m.largo * parpadeo * (1.25 if furia > 1.0 else 1.0)
	var ancho: float = m.ancho
	var c: Color = m.color
	ci.draw_colored_polygon(PackedVector2Array([p + lado * ancho * 0.5, p + dir * largo, p - lado * ancho * 0.5]), Color(c, 0.85 * alfa))
	ci.draw_colored_polygon(PackedVector2Array([p + lado * ancho * 0.28, p + dir * largo * 0.6, p - lado * ancho * 0.28]), Color(1, 0.95, 0.85, 0.9 * alfa))

## Humo y chispas de los boquetes en la fase 2 (llamar cada cuadro desde el juego).
static func efectos(j, e, dt: float) -> void:
	if e.fase_jefe != 2:
		return
	var A := arte(String(e.def.id))
	if A.is_empty():
		return
	var base := Transform2D(e.inclinacion, Vector2(e.escala, e.escala), 0.0, e.pos)
	for p in A.humo:
		if randf() < dt * 5.0:
			j.ef.humo(base * p, 4.0, 0.7)
		if randf() < dt * 1.5:
			j.ef.chispas(base * p, 3, Color("ffb45a"), 90.0, 0.3)
