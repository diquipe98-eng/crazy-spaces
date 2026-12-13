extends Node
## Mide el rendimiento de una partida avanzada (etapa 4, todas las armas al máximo,
## jugador invencible que da vueltas). Con ventana para que cuente el dibujo:
##   godot --path . res://tests/prueba_rendimiento.tscn -- [--segundos=20] [--etapa=3] [--jefe]
##   [--foto=<ruta absoluta .png> --foto_t=6]
## Imprime ms de lógica (_process), ms por cuadro, FPS y cuántas cosas hay vivas.

var juego
var segundos := 20.0
var t := 0.0
var cuadros := 0
var suma_proc := 0.0
var suma_cuadro := 0.0
var peor_cuadro := 0.0
var maximos := {}
var suma_rcpu := 0.0
var suma_rgpu := 0.0
var _ultimo := 0
var _foto_t := 6.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--segundos="):
			segundos = float(a.split("=")[1])
	var etapa := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--foto_t="):
			_foto_t = float(a.split("=")[1])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--etapa="):
			etapa = int(a.split("=")[1])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Progreso.guardado_activo = false
	Progreso.saltar_tutorial()
	seed(777)
	juego = load("res://scenes/juego.tscn").instantiate()
	add_child(juego)
	await get_tree().process_frame
	juego.nueva_partida()
	juego.estado = "jugando"
	juego.jefes_derrotados = etapa
	juego.tiempo = 600.0
	juego._oleada_critica = true
	juego.prox_jefe = 1e9
	juego.espera_jefe_hasta = 1e9
	var con_jefe := "--jefe" in OS.get_cmdline_user_args()   # sin mejoras y con el jefe de la etapa ya
	if con_jefe:
		juego.prox_jefe = 0.0
		juego.espera_jefe_hasta = 0.0
	for m in ([] if con_jefe else Datos.MEJORAS):
		if m.has("arma") or m.id in ["dmg", "rate", "crit", "pierce", "explode", "nova", "bomb"]:
			for k in mini(int(m.max), 8):
				juego.N.aplicar_mejora(m.id)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_ultimo = Time.get_ticks_usec()

func _process(_d: float) -> void:
	if juego == null or juego.N == null:
		return
	if juego.estado == "mejora":
		juego.estado = "jugando"
	juego.mejoras_pendientes = 0
	juego.N.inv = 1.0
	juego.N.pos = Vector2.from_angle(t * 0.7) * 220.0
	juego.arrojar_bomba()
	var ahora := Time.get_ticks_usec()
	var cuadro := (ahora - _ultimo) / 1000.0
	_ultimo = ahora
	t += _d
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--foto=") and t > _foto_t and not has_meta("foto"):
			set_meta("foto", true)
			get_viewport().get_texture().get_image().save_png(a.split("=")[1])
	if t < 3.0:
		return   # deja que se llene la arena
	cuadros += 1
	suma_cuadro += cuadro
	peor_cuadro = maxf(peor_cuadro, cuadro)
	if cuadro > 50.0:
		print("PICO %.1f ms en t=%.1f estado=%s" % [cuadro, t, juego.estado])
	var vp := get_viewport().get_viewport_rid()
	suma_rcpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
	suma_rgpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	suma_proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	for k in ["enemigos", "balas", "balas_enemigas", "recogibles"]:
		maximos[k] = maxi(maximos.get(k, 0), juego.get(k).size())
	maximos["particulas"] = maxi(maximos.get("particulas", 0), juego.ef.particulas.size())
	if t >= segundos + 3.0:
		var prom := suma_cuadro / cuadros
		print("cuadros %d · lógica %.2f ms · cuadro %.2f ms (%.0f FPS) · peor %.1f ms" % [cuadros, suma_proc / cuadros, prom, 1000.0 / prom, peor_cuadro])
		print("render CPU %.2f ms · render GPU %.2f ms" % [suma_rcpu / cuadros, suma_rgpu / cuadros])
		var hist := {}
		for q in juego.ef.particulas:
			hist[q.tipo] = hist.get(q.tipo, 0) + 1
		print("partículas por tipo (0 chispa,1 fuego,2 humo,3 pixel,4 destello,5 brasa,6 frag,7 escombro): ", hist)
		print("máximos vivos: ", maximos, " · bajas ", juego.bajas)
		get_tree().quit()
