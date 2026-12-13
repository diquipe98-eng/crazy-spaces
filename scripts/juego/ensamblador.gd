class_name Ensamblador
## Arma la textura de una nave a partir de sus 4 piezas.
##
## Arte: res://art/piezas/<id>.png (render 3D de tools/blender/naves3d.py, lienzo
## común de 96 unidades, a 2 px por unidad). Si falta, recorte PROVISIONAL de la nave plantilla, centrada en un
## lienzo común de LADO x LADO (todas las naves miden 76 de alto y comparten eje):
##   motor = franja de abajo · arma = punta central · casco = columna central · alas = laterales.
## Cuando llegue el arte definitivo basta con poner res://art/piezas/<id>.png (mismo
## lienzo y anclajes) y se usará en lugar del recorte.
## Las texturas se registran en Datos con la clave "nave://casco,alas,motor,arma",
## así Datos.tex(clave) y Datos.silueta(clave) funcionan como con cualquier sprite.

const LADO := 96
const ALTO_NAVE := 76
const MOTOR_DESDE := 58     ## filas de la nave (0..75) desde las que empieza el motor
const ARMA_HASTA := 16      ## filas de la punta que son el arma
const CASCO_MEDIO := 9.0    ## semiancho de la columna central (casco y arma)
const ORDEN := ["motor", "alas", "casco", "arma"]   ## de abajo arriba al componer

static var _imagenes := {}

static func clave(d: Dictionary) -> String:
	return "nave://" + ",".join(Datos.RANURAS.map(func(r): return String(d.get(r, "drift_" + r))))

## Textura del diseño (se compone una vez y queda en caché). Devuelve la clave para Datos.tex().
static func registrar(d: Dictionary) -> String:
	var k := clave(d)
	if not Datos._cache_tex.has(k):
		var casco := imagen_pieza(String(d.get("casco", "drift_casco")))
		var n := casco.get_width()
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for r in ORDEN:
			var p := imagen_pieza(String(d.get(r, "drift_" + r)))
			if p.get_width() != n:
				p = p.duplicate()
				p.resize(n, n, Image.INTERPOLATE_BILINEAR)
			var desplaza := Vector2i.ZERO
			if r == "arma":
				# si el casco es más corto que el de la plantilla del arma, la punta bajaría
				# flotando: se baja hasta apoyarla en el casco
				var hueco := _fila_alta(casco) - _fila_baja(p) - 1
				if hueco > 0:
					desplaza.y = hueco
			img.blend_rect(p, Rect2i(0, 0, n, n), desplaza)
		Datos._cache_tex[k] = ImageTexture.create_from_image(_recortar(img))
	return k

## Imagen LADO x LADO de una pieza (arte definitivo si existe, si no el recorte).
static func imagen_pieza(id: String) -> Image:
	if _imagenes.has(id):
		return _imagenes[id]
	var ruta := "res://art/piezas/%s.png" % id
	var img: Image
	if ResourceLoader.exists(ruta):
		img = Datos.tex(ruta).get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
	else:
		var p := Datos.pieza(id)
		img = _recorte(String(p.nave), String(p.ranura))
	_imagenes[id] = img
	return img

static func _recorte(nave_id: String, ranura: String) -> Image:
	var src: Image = Datos.tex("res://art/naves/%s.png" % nave_id).get_image()
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var out := Image.create(LADO, LADO, false, Image.FORMAT_RGBA8)
	var ox := (LADO - src.get_width()) / 2
	var oy := (LADO - src.get_height()) / 2
	for y in src.get_height():
		for x in src.get_width():
			var c := src.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			var dx := absf(ox + x + 0.5 - LADO / 2.0)
			var r := "alas"
			if y >= MOTOR_DESDE:
				r = "motor"
			elif dx <= CASCO_MEDIO:
				r = "arma" if y < ARMA_HASTA else "casco"
			if r == ranura:
				out.set_pixel(ox + x, oy + y, c)
	return out

## Primera fila con píxeles en la columna central (o LADO si no hay).
static func _fila_alta(img: Image) -> int:
	var n := img.get_width()
	var m := maxi(4, n / 24)
	for y in n:
		for x in range(n / 2 - m, n / 2 + m):
			if img.get_pixel(x, y).a > 0.5:
				return y
	return n

## Última fila con píxeles (o -1).
static func _fila_baja(img: Image) -> int:
	var u := img.get_used_rect()
	return u.end.y - 1 if u.size.y > 0 else -1

## Quita los bordes vacíos pero deja la nave centrada en X (el eje de giro).
static func _recortar(img: Image) -> Image:
	var u := img.get_used_rect()
	if u.size == Vector2i.ZERO:
		return img
	var medio := img.get_width() / 2
	var semi := maxi(medio - u.position.x, u.end.x - medio)
	return img.get_region(Rect2i(medio - semi, u.position.y, semi * 2, u.size.y))
