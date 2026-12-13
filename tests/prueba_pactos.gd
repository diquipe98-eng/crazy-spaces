extends Node
## Pactos (ventaja + precio), evoluciones (salen primero al cumplir requisitos) y tope del
## robo de vida.  godot --headless --path . res://tests/prueba_pactos.tscn
var fallos := 0

func ok(c: bool, txt: String) -> void:
	if not c:
		fallos += 1
		print("  ✗ ", txt)

func _ready() -> void:
	Progreso.guardado_activo = false
	Progreso.saltar_tutorial()
	var j = load("res://scenes/juego.tscn").instantiate()
	add_child(j)
	j.set_process(false)
	await get_tree().process_frame
	j.nueva_partida()
	var N = j.N
	# pactos: la ventaja y el precio
	var cad: float = N.cadencia
	var dano: float = N.dano
	j.elegir_mejora("gatillo")
	ok(is_equal_approx(N.cadencia, cad * 1.6) and is_equal_approx(N.dano, dano * 0.78), "gatillo loco")
	var mv: float = j._mult_vida()
	j.elegir_mejora("avaricia")
	ok(N.xp_mult >= 1.5 and j._mult_vida() > mv * 1.2, "avaricia sube XP y vida enemiga")
	N.vida_max = 4
	N.vida = 4
	j.elegir_mejora("aliento")
	dano = N.dano
	N.vida = 1
	N.actualizar(0.016, Vector2.ZERO, Vector2.ZERO)
	ok(is_equal_approx(N.dano, dano * 1.9), "último aliento se activa con 1 vida")
	N.vida = 2
	N.actualizar(0.016, Vector2.ZERO, Vector2.ZERO)
	ok(is_equal_approx(N.dano, dano), "último aliento se apaga al curarte")
	var tomadas: int = j.mejoras_tomadas.size()
	j.elegir_mejora("caos")
	j.elegir_mejora("hp")
	ok(j.mejoras_tomadas.size() >= tomadas + 2 and N.enemigos_mult > 1.2, "núcleo caótico da una común extra y más enemigos")
	# los pactos no se repiten
	ok(not j.mejoras_elegibles().any(func(m): return m.id == "gatillo"), "un pacto solo se toma una vez")
	# evoluciones: no salen sin requisitos; con ellos, salen primero
	ok(not j.tirar_opciones(false).any(func(m): return int(m.rar) == 4), "sin requisitos no hay evolución")
	for k in 3: j.elegir_mejora("drone")
	for k in 2: j.elegir_mejora("rate")
	var ops: Array = j.tirar_opciones(false)
	ok(ops.size() > 0 and ops[0].id == "evo_dron", "con dron 3 + cadencia 2 la primera carta es Enjambre")
	var drones: int = N.drones
	j.elegir_mejora("evo_dron")
	ok(N.drones == drones + 2 and N.dron_cd_mult < 0.7, "Enjambre aplica")
	# robo de vida con espera
	N.robo_vida = 1.0
	N.vida = 1
	N.vida_max = 9
	N.robo_espera = 0.0
	for k in 5:
		j._generar_enemigo("grunt", false)
		j.matar_enemigo(j.enemigos[-1], true)
	ok(N.vida == 2, "robo de vida: una sola curación por espera (vida %d)" % N.vida)
	print("RESULTADO: ", "OK" if fallos == 0 else "%d FALLOS" % fallos)
	get_tree().quit(0 if fallos == 0 else 1)
