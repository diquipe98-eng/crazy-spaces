extends Node
## Tomas para videos: un piloto automático juega una escena y Movie Maker la graba.
##   godot --path . --write-movie <ruta.avi> --fixed-fps 60 --resolution 1920x1080 \
##         res://tests/grabar.tscn -- --escena=inicio|caos|jefe [--etapa=N] [--segundos=12]
##         [--fase2=6] [--semilla=3]
## inicio: primeros minutos con subidas de nivel (se ve la elección de cartas).
## caos: etapa avanzada con todas las armas. jefe: el jefe de la etapa, con fase 2 a los --fase2 s.

var juego
var escena := "inicio"
var segundos := 12.0
var fase2 := -1.0
var t := 0.0
var _t_carta := 0.0
var _rumbo := 0.0

func _arg(k: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.split("=", true, 1)[1]
	return def

func _ready() -> void:
	escena = _arg("escena", "inicio")
	segundos = float(_arg("segundos", "12"))
	fase2 = float(_arg("fase2", "-1"))
	var etapa := int(_arg("etapa", "0"))
	Progreso.guardado_activo = false
	Progreso.saltar_tutorial()
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Musica"), true)   # la música va en el montaje
	seed(int(_arg("semilla", "3")))
	juego = load("res://scenes/juego.tscn").instantiate()
	add_child(juego)
	await get_tree().process_frame
	juego.nueva_partida()
	juego.estado = "jugando"
	juego.jefes_derrotados = etapa
	match escena:
		"inicio":
			juego.prox_jefe = 1e9
			juego.espera_jefe_hasta = 1e9
		"caos":
			juego.tiempo = 420.0
			juego._oleada_critica = true
			juego.prox_jefe = 1e9
			juego.espera_jefe_hasta = 1e9
			for m in Datos.MEJORAS:
				if m.has("arma") or m.id in ["dmg", "rate", "crit", "pierce", "explode", "nova", "bomb"]:
					for k in mini(int(m.max), 6):
						juego.N.aplicar_mejora(m.id)
		"jefe":
			juego.tiempo = 300.0
			juego.prox_jefe = 0.0
			juego.espera_jefe_hasta = 0.0
			if _arg("armas", "") == "max":   # todo al máximo: la pelea más vistosa
				for m in Datos.MEJORAS:
					if m.has("arma") or m.id in ["dmg", "rate", "crit", "pierce", "explode", "nova", "bomb"]:
						for k in mini(int(m.max), 6):
							juego.N.aplicar_mejora(m.id)
			else:
				for id in ["multi", "multi", "dmg", "dmg", "rate", "drone", "drone", "orbit", "missile"]:
					juego.N.aplicar_mejora(id)

func _process(dt: float) -> void:
	if juego == null or juego.N == null:
		return
	t += dt
	if juego.estado == "pausa":   # perder el foco de la ventana pausa el juego: no en la grabación
		juego.continuar()
	var N = juego.N
	N.vida = N.vida_max          # la toma no se corta por morir
	if juego.estado == "mejora":
		_t_carta += dt
		if _t_carta > 1.7:       # deja ver las cartas y elige la más rara
			_t_carta = 0.0
			var mejor = null
			for c in juego.pantallas._tarjetas.get_children():
				if mejor == null or int(c.mejora.rar) > int(mejor.mejora.rar):
					mejor = c
			if mejor:
				juego.elegir_mejora(mejor.mejora.id)
		return
	if escena == "inicio":
		juego.ganar_xp(dt * 9.0)  # más subidas de nivel de lo normal
	if juego.jefe and _arg("armas", "") == "max" and not has_meta("tanque"):
		set_meta("tanque", true)   # aguanta lo suficiente para que se vea la pelea
		juego.jefe.vida_max *= 5.0
		juego.jefe.vida = juego.jefe.vida_max
	var muere := float(_arg("muere", "-1"))
	if juego.jefe and muere > 0.0 and t > muere and not has_meta("remate"):
		set_meta("remate", true)
		juego.jefe.vida = 1.0
	if escena == "jefe" and fase2 > 0.0 and t > fase2 and juego.jefe and juego.jefe.fase_jefe == 1:
		juego.jefe.vida = juego.jefe.vida_max * Datos.JEFE_FASE2_UMBRAL * 0.98
	_pilotar(N, dt)
	if (escena == "caos" or _arg("armas", "") == "max") and int(t * 10.0) % 37 == 0:
		juego.arrojar_bomba()
	if t >= segundos:
		get_tree().quit()

## Vuela en curvas suaves y se aparta de enemigos y balas cercanas.
func _pilotar(N, dt: float) -> void:
	_rumbo += dt * (0.9 + 0.6 * sin(t * 0.37))
	var deseo := Vector2.from_angle(_rumbo) * 0.8
	for b in juego.balas_enemigas:
		var d: Vector2 = N.pos - b.pos
		if d.length() < 70.0:
			deseo += d.normalized() * (70.0 - d.length()) / 25.0
	for e in juego.enemigos:
		var d: Vector2 = N.pos - e.pos
		if d.length() < 110.0:
			deseo += d.normalized() * (110.0 - d.length()) / 40.0
	if juego.arena:
		var c: Vector2 = juego.arena.centro + Vector2(0, 120)   # bajo el jefe
		deseo += (c - N.pos) / 140.0
	N.pos += deseo.limit_length(1.0) * 175.0 * dt
	if juego.arena:
		juego.limitar_jugador()
