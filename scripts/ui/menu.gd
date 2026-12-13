extends Control
## Menú principal: inicio, hangar (armar la nave por piezas) y ajustes.

var _vista := "inicio"
var _inicio: Control
var _hangar: Control
var _ajustes: Control
var _indice := 0              ## plantilla mostrada en la fila PLANTILLA
var _t := 0.0
var _boton_equipar: Boton
var _prueba := {}             ## diseño que se está probando en el hangar (ranura -> pieza)
var _filas_ranura := {}       ## ranura -> Boton del centro de su fila
var _fila_plantilla: Boton
var _guia: Tutorial
var _posiciones: Posiciones
var _top: PanelTop10          ## top 10 global a la derecha del inicio
var _perfil: PerfilPiloto
var _bienvenida: Bienvenida
var _b_jugar: Boton
const ANCHO_TOP := 232.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Audio.musica("menu", 0.8)
	for i in Datos.NAVES.size():
		if Datos.NAVES[i].id == Progreso.nave_equipada:
			_indice = i
	_inicio = _vista_nueva()
	var v := _columna(_inicio)
	v.offset_right = -(ANCHO_TOP + 18.0)   # columna a la izquierda; a la derecha el top 10
	_espacio(v, 146)
	var jugar := _boton(v, "JUGAR", Color("ffe36b"), 190, 36, 12)
	jugar.pulsado.connect(_jugar)
	_b_jugar = jugar
	var f := _fila(v)
	_boton(f, "HANGAR", Color("5ad1ff"), 92, 28).pulsado.connect(func(): _ir("hangar"))
	var rec := _boton(f, "MARCADORES", Color("ffd23a"), 104, 28)
	rec.pulsado.connect(func(): _ir("records"))
	_boton(f, "AJUSTES", Color("c58cff"), 92, 28).pulsado.connect(func(): _ir("ajustes"))
	if Datos.URL_DONACIONES != "":
		var apoyar := _boton(v, "APOYAR", Color("ff7aa8"), 120, 24, 8)
		apoyar.icono = Datos.tex("res://art/hud/heart.png")
		apoyar.pulsado.connect(Datos.abrir_donaciones)

	_hangar = _vista_nueva()
	var hv := _columna(_hangar)
	hv.offset_left = 330.0      # piezas a la derecha; la nave y sus barras se dibujan a la izquierda
	hv.offset_right = -14.0
	hv.add_theme_constant_override("separation", 6)
	_espacio(hv, 14)
	for r in Datos.RANURAS:
		var fr := _fila(hv)
		_boton(fr, "<", Color("5ad1ff"), 26, 30).pulsado.connect(_cambiar_pieza.bind(r, -1))
		var b := _boton(fr, Datos.NOMBRE_RANURA[r], Color("5ad1ff"), 176, 30, 7)
		b.pulsado.connect(_cambiar_pieza.bind(r, 1))
		_filas_ranura[r] = b
		_boton(fr, ">", Color("5ad1ff"), 26, 30).pulsado.connect(_cambiar_pieza.bind(r, 1))
	var fp := _fila(hv)
	_boton(fp, "<", Color("c58cff"), 26, 30).pulsado.connect(func(): _cambiar_plantilla(-1))
	_fila_plantilla = _boton(fp, "PLANTILLA", Color("c58cff"), 176, 30, 7)
	_fila_plantilla.pulsado.connect(func(): _cambiar_plantilla(0))
	_boton(fp, ">", Color("c58cff"), 26, 30).pulsado.connect(func(): _cambiar_plantilla(1))
	_espacio(hv, 4)
	_boton_equipar = _boton(hv, "EQUIPAR", Color("ffe36b"), 200, 32, 9)
	_boton_equipar.pulsado.connect(_equipar)
	_boton(hv, "VOLVER", Color("ff7892"), 120, 26).pulsado.connect(func(): _ir("inicio"))

	_ajustes = _vista_nueva()
	var av := _columna(_ajustes)
	_espacio(av, 20)
	var c := CenterContainer.new()
	c.add_child(PanelAjustes.new())
	av.add_child(c)
	var af := _fila(av)
	_boton(af, "CÓMO JUGAR", Color("19e6ff"), 130, 26, 8).pulsado.connect(func(): _guia.abrir_guia())
	_boton(af, "CAMBIAR NOMBRE", Color("ffe36b"), 150, 26, 8).pulsado.connect(func(): _bienvenida.abrir(false))
	_boton(af, "VOLVER", Color("ff7892"), 120, 26).pulsado.connect(func(): _ir("inicio"))
	_top = PanelTop10.new()
	_top.anchor_left = 1.0
	_top.anchor_right = 1.0
	_top.anchor_bottom = 1.0
	_top.offset_left = -ANCHO_TOP - 10.0
	_top.offset_right = -10.0
	_top.offset_top = 14.0
	_top.offset_bottom = -14.0
	_inicio.add_child(_top)
	_perfil = PerfilPiloto.new()
	add_child(_perfil)
	_top.ver_perfil.connect(func(id: String): _perfil.abrir(id))
	_posiciones = Posiciones.new()
	_posiciones.visible = false
	add_child(_posiciones)
	_posiciones.volver.connect(func(): _ir("inicio"))
	_guia = Tutorial.new()
	add_child(_guia)
	_guia.cerrado.connect(func(): _ir(_vista))
	_guia.repetir.connect(_jugar)
	_bienvenida = Bienvenida.new()
	add_child(_bienvenida)
	_bienvenida.cerrado.connect(func(): _ir(_vista))
	_ir("inicio")
	if "--jugar" in OS.get_cmdline_user_args():
		_jugar.call_deferred()
	elif Progreso.piloto == "" and not Red.conectado():
		_bienvenida.abrir(true)
	# enlace de "olvidé mi contraseña": pedir la nueva en MARCADORES
	Red.pide_clave_nueva.connect(func():
		_bienvenida.visible = false
		_ir("records")
		_posiciones._abrir_form("nueva_clave"))
	# si entra con su cuenta (p. ej. desde el enlace del correo) sobra la bienvenida
	Red.sesion_cambiada.connect(func():
		if Red.conectado() and _bienvenida.abierta():
			_bienvenida.visible = false
			_ir(_vista))
	# llegó el progreso de la nube: banco, piezas y nave pueden haber cambiado
	Red.progreso_sincronizado.connect(func():
		if _vista == "hangar":
			_refrescar_hangar()
		queue_redraw())

func _vista_nueva() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	return c

func _columna(c: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 8)
	c.add_child(v)
	return v

func _fila(p: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	return h

func _espacio(p: Control, alto: float) -> void:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, alto)
	p.add_child(s)

func _boton(p: Control, texto: String, color: Color, ancho: float, alto: float, tam := 9) -> Boton:
	var b := Boton.new(texto, color, tam)
	b.custom_minimum_size = Vector2(ancho, alto)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.add_child(b)
	return b

func _ir(v: String) -> void:
	_vista = v
	_inicio.visible = v == "inicio"
	_hangar.visible = v == "hangar"
	_ajustes.visible = v == "ajustes"
	_posiciones.visible = v == "records"
	if v == "inicio" and _top:
		_top.refrescar()
	if v == "records":
		_posiciones.abrir()
		if not Ajustes.es_tactil():
			await get_tree().process_frame
			_posiciones._b_global.grab_focus()
		return
	if v == "hangar":
		_prueba = Progreso.diseno.duplicate()   # lo que se probó sin comprar no se queda
		_refrescar_hangar()
	if not Ajustes.es_tactil() and not _bienvenida.abierta():
		await get_tree().process_frame
		var bs := (_inicio if v == "inicio" else (_hangar if v == "hangar" else _ajustes)).find_children("*", "Boton", true, false)
		if bs.size() > 0:
			bs[0].grab_focus()

func _jugar() -> void:
	Audio.sfx("sector")
	get_tree().change_scene_to_file("res://scenes/juego.tscn")

## Recorre las piezas de una ranura (las 10 plantillas) y la prueba en la nave.
func _cambiar_pieza(r: String, d: int) -> void:
	var lista := Datos.piezas_de_ranura(r)
	var i := lista.find(Datos.pieza(_prueba[r]))
	_prueba[r] = lista[posmod(i + d, lista.size())].id
	Audio.sfx("ui_click", -6.0)
	_refrescar_hangar()

## d = 0: aplica la plantilla mostrada; ±1: pasa a la siguiente y la aplica.
func _cambiar_plantilla(d: int) -> void:
	_indice = posmod(_indice + d, Datos.NAVES.size())
	_prueba = Datos.diseno_de_plantilla(Datos.NAVES[_indice].id)
	_refrescar_hangar()

## Piezas del diseño probado que aún no tienes.
func _faltan() -> Array:
	var out := []
	for r in Datos.RANURAS:
		if not Progreso.pieza_disponible(_prueba[r]):
			out.append(Datos.pieza(_prueba[r]))
	return out

func _costo(faltan: Array) -> int:
	var c := 0
	for p in faltan:
		c += int(p.precio)
	return c

func _equipar() -> void:
	var faltan := _faltan()
	if _costo(faltan) > Progreso.banco:
		return
	for p in faltan:
		Progreso.comprar_pieza(p.id)
	Progreso.equipar_diseno(_prueba)
	Audio.sfx("mejora")
	_refrescar_hangar()

func _refrescar_hangar() -> void:
	if _prueba.is_empty():
		_prueba = Progreso.diseno.duplicate()
	for r in Datos.RANURAS:
		var p := Datos.pieza(_prueba[r])
		var b: Boton = _filas_ranura[r]
		b.texto = "%s · %s" % [Datos.NOMBRE_RANURA[r], p.nombre]
		var mod_txt := _texto_mod(p)
		if Progreso.pieza_disponible(p.id):
			b.subtexto = mod_txt
		else:
			b.subtexto = "%d CHATARRA · %s" % [p.precio, mod_txt]
		b.color = Color("5ad1ff") if Progreso.pieza_disponible(p.id) else Color("ffd34d")
		b.queue_redraw()
	var n: Dictionary = Datos.NAVES[_indice]
	_fila_plantilla.texto = "PLANTILLA · %s" % n.nombre
	_fila_plantilla.subtexto = "TUYA (RÉCORD)" if Progreso.nave_desbloqueada(n.id) else "RÉCORD %d O COMPRA" % n.puntaje
	_fila_plantilla.queue_redraw()
	var faltan := _faltan()
	if faltan.is_empty():
		var igual := true
		for r in Datos.RANURAS:
			igual = igual and _prueba[r] == Progreso.diseno.get(r, "")
		_boton_equipar.texto = "EQUIPADA" if igual else "EQUIPAR"
		_boton_equipar.subtexto = ""
		_boton_equipar.desactivado = igual
	else:
		var costo := _costo(faltan)
		_boton_equipar.texto = "COMPRAR Y EQUIPAR"
		_boton_equipar.subtexto = "%d CHATARRA (%d PIEZA%s)" % [costo, faltan.size(), "S" if faltan.size() > 1 else ""]
		_boton_equipar.desactivado = costo > Progreso.banco
	_boton_equipar.queue_redraw()

## "DAÑO x1.18 · CADENCIA x1.05" de una pieza (o "SIN RASGOS").
func _texto_mod(p: Dictionary) -> String:
	var nombres := {"dano": "DAÑO", "cadencia": "CADENCIA", "vel": "VELOCIDAD", "vel_bala": "VEL. BALA",
		"dash": "DASH", "vida": "VIDA", "escudo": "ESCUDO", "crit": "CRÍTICO", "perfora": "PERFORA", "revivir": "RENACE"}
	var t := []
	for k in p.mod:
		var v = p.mod[k]
		if k == "crit":
			t.append("+%d%% CRÍTICO" % roundi(v * 100.0))
		elif k in Datos.RASGOS_MULT:
			t.append("%s x%.2f" % [nombres[k], v])
		else:
			t.append("+%d %s" % [v, nombres[k]])
	for m in p.inicio:
		t.append(String(Datos.mejora(m).n).to_upper())
	return " · ".join(t) if t.size() else "SIN RASGOS"

func _unhandled_input(ev: InputEvent) -> void:
	if _guia.abierto() or _vista == "records" or _perfil.visible or _bienvenida.abierta():
		return
	if ev.is_action_pressed("ui_cancel") and _vista != "inicio":
		Audio.sfx("ui_atras")
		_ir("inicio")

func _process(d: float) -> void:
	_t += d
	queue_redraw()

func _draw() -> void:
	var t := get_viewport_rect().size
	var cx := t.x * 0.5
	match _vista:
		"inicio":
			var logo := Datos.tex("res://art/menu/logo.png")
			var izq := (t.x - ANCHO_TOP - 18.0) * 0.5   # centro de la columna izquierda
			var w = min(270.0, t.x - ANCHO_TOP - 40.0)
			var h = w * logo.get_height() / logo.get_width()
			var flota := sin(_t * 1.6) * 3.0
			draw_texture_rect(logo, Rect2(Vector2(izq - w * 0.5, 8 + flota), Vector2(w, h)), false)
			if Progreso.piloto != "":
				var y := _b_jugar.global_position.y - global_position.y - 7.0   # justo encima de JUGAR
				var et := "PILOTO  "
				var ancho := Texto.ancho(et, 6) + Texto.ancho(Progreso.piloto, 8)
				Texto.dibujar(self, Vector2(izq - ancho * 0.5, y), et, 6, Color(0.7, 0.8, 1.0, 0.85))
				Texto.dibujar(self, Vector2(izq - ancho * 0.5 + Texto.ancho(et, 6), y + 1), Progreso.piloto, 8, Color("ffe36b"))
				if Red.configurado():
					var nube := "PROGRESO GUARDADO EN LA NUBE" if Red.conectado() else "SIN CUENTA: PROGRESO SOLO EN ESTE EQUIPO"
					var col := Color(0.45, 0.95, 0.75, 0.8) if Red.conectado() else Color(1.0, 0.65, 0.5, 0.75)
					Texto.dibujar(self, Vector2(izq, y - 9), nube, 5, col, HORIZONTAL_ALIGNMENT_CENTER)
		"hangar":
			var info := Datos.combinar(_prueba)
			Texto.dibujar(self, Vector2(cx, 26), "HANGAR", 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			# banco de chatarra
			var txt := "%d" % Progreso.banco
			Texto.dibujar(self, Vector2(t.x - 14, 24), txt, 10, Color("ffd34d"), HORIZONTAL_ALIGNMENT_RIGHT)
			draw_texture_rect(Datos.tex("res://art/hud/gear.png"), Rect2(t.x - 18 - Texto.ancho(txt, 10) - 15, 12, 14, 14), false)
			Texto.dibujar(self, Vector2(t.x - 14, 36), "BANCO", 6, Color(0.75, 0.85, 1.0, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
			# la nave probada sobre la plataforma
			var plat := Datos.tex("res://art/menu/plataforma.png")
			var pw := 150.0
			var ph := pw * plat.get_height() / plat.get_width()
			var sx := 165.0
			var base_y := 120.0
			draw_texture_rect(plat, Rect2(Vector2(sx - pw * 0.5, base_y - ph * 0.42), Vector2(pw, ph)), false, Color(1, 1, 1, 0.9))
			var plantilla := Datos.plantilla_de(_prueba)
			var flota := sin(_t * 2.0) * 3.0
			if plantilla != "":
				var hoja := Datos.tex("res://art/naves/%s_giro.png" % plantilla)
				var cel: Vector2i = Datos.GIRO_TAM[plantilla]
				var cuadro := int(_t * 12.0) % Datos.GIRO_CUADROS
				var src := Rect2(Vector2((cuadro % Datos.GIRO_COLUMNAS) * cel.x, (cuadro / Datos.GIRO_COLUMNAS) * cel.y), Vector2(cel))
				var dst := Rect2(Vector2(sx, base_y - 40 + flota) - Vector2(cel) * 0.5, Vector2(cel))
				draw_texture_rect_region(hoja, dst, src)
			else:
				# las mezclas no tienen hoja de giro: se balancean un poco
				var tex := Datos.tex(Ensamblador.registrar(_prueba))
				var esc := 1.25
				draw_set_transform(Vector2(sx, base_y - 40 + flota), sin(_t * 1.3) * 0.12, Vector2(esc, esc))
				draw_texture(tex, -tex.get_size() * 0.5)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			Texto.dibujar(self, Vector2(sx, base_y + 52), info.nombre, 11, info.color, HORIZONTAL_ALIGNMENT_CENTER)
			_estadisticas(info, Vector2(30, base_y + 66), true)
		"ajustes":
			Texto.dibujar(self, Vector2(cx, 30), "AJUSTES", 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)

## Ficha de la nave: barras comparables entre naves, rasgo y armas iniciales.
func _estadisticas(n: Dictionary, o: Vector2, libre: bool) -> void:
	var m: Dictionary = n.get("mod", {})
	var base: Dictionary = Datos.JUGADOR_BASE
	var filas := [
		["VIDA", float(base.vida + int(m.get("vida", 0))), 10.0, "%d"],
		["DAÑO", base.dano * float(m.get("dano", 1.0)), base.dano * 1.5, "%.0f"],
		["CADENCIA", base.cadencia * float(m.get("cadencia", 1.0)), base.cadencia * 1.25, "%.1f/s"],
		["VELOCIDAD", base.vel_max * float(m.get("vel", 1.0)), base.vel_max * 1.2, "%.0f"],
		["DASH", base.dash_recarga * float(m.get("dash", 1.0)), base.dash_recarga, "%.1f s"],
		["ESCUDO", float(m.get("escudo", 0)), 2.0, "%d"],
	]
	var a := 1.0 if libre else 0.55
	var ancho := 120.0
	for i in filas.size():
		var f: Array = filas[i]
		var y := o.y + i * 17.0
		Texto.dibujar(self, Vector2(o.x, y + 6), f[0], 6, Color(0.75, 0.85, 1.0, a))
		var frac := clampf(f[1] / f[2], 0.0, 1.0)
		if f[0] == "DASH":
			frac = clampf(1.6 - f[1] / f[2], 0.0, 1.0)   # menos recarga = mejor
		var r := Rect2(o.x + 62, y, ancho, 6)
		draw_rect(r, Color(0.05, 0.06, 0.15, 0.85))
		draw_rect(Rect2(r.position, Vector2(ancho * frac, 6)), Color(n.color, a))
		draw_rect(Rect2(r.position, Vector2(ancho * frac, 2)), Color(1, 1, 1, 0.35 * a))
		draw_rect(r, Color(0.6, 0.8, 1.0, 0.4), false, 1.0)
		Texto.dibujar(self, Vector2(r.end.x + 6, y + 6), f[3] % f[1], 6, Color(1, 1, 1, a))
	var y2 := o.y + filas.size() * 17.0 + 8
	Texto.dibujar(self, Vector2(o.x, y2 + 6), "RASGO", 6, Color(1, 0.88, 0.45, a))
	var lineas := _partir(String(n.get("rasgo", "")).to_upper(), 6, 190.0)
	for i in lineas.size():
		Texto.dibujar(self, Vector2(o.x + 62, y2 + 6 + i * 10), lineas[i], 6, Color(1, 1, 1, a))
	y2 += (lineas.size() - 1) * 10
	var inicio: Array = n.get("inicio", [])
	if not inicio.is_empty():
		var nombres := inicio.map(func(id): return String(Datos.mejora(id).n).to_upper())
		Texto.dibujar(self, Vector2(o.x, y2 + 22), "INICIA CON", 6, Color(1, 0.88, 0.45, a))
		var l2 := _partir(" + ".join(nombres), 6, 190.0)
		for i in l2.size():
			Texto.dibujar(self, Vector2(o.x + 62, y2 + 22 + i * 10), l2[i], 6, Color(1, 1, 1, a))

func _partir(s: String, tam: int, ancho: float) -> Array:
	var out := []
	var actual := ""
	for w in s.split(" "):
		var prueba := w if actual == "" else actual + " " + w
		if Texto.ancho(prueba, tam) > ancho and actual != "":
			out.append(actual)
			actual = w
		else:
			actual = prueba
	if actual != "":
		out.append(actual)
	return out
