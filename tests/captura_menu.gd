extends Node
## Capturas del menú: inicio, hangar y ajustes.
func _ready() -> void:
	Progreso.guardado_activo = false
	Progreso.saltar_tutorial()
	var m = load("res://scenes/menu.tscn").instantiate()
	add_child(m)
	DirAccess.make_dir_recursive_absolute("user://capturas")
	for v in ["inicio", "hangar", "ajustes"]:
		m._ir(v)
		for i in 20:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("user://capturas/menu_%s.png" % v)
	# hangar con una mezcla probada (sin comprar) y banco con chatarra
	Progreso.banco = 340
	m._ir("hangar")
	m._prueba = {"casco": "vortex_casco", "alas": "phoenix_alas", "motor": "leviathan_motor", "arma": "wraith_arma"}
	m._refrescar_hangar()
	for i in 20:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("user://capturas/menu_hangar_mezcla.png")
	get_tree().quit()
