extends Node
## Guarda las texturas procedurales de los jefes (normal y fase 2) para revisarlas:
##   godot --headless --path . res://tests/volcar_jefes.tscn -- <carpeta absoluta>
func _ready() -> void:
	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://jefes"
	DirAccess.make_dir_recursive_absolute(dir)
	for id in ["centinela", "mecanico", "colmena", "overlord", "vacio"]:
		printerr("construyendo ", id)
		var t0 := Time.get_ticks_msec()
		var A: Dictionary = JefeArte.call_static("_" + id)
		A.base.get_image().save_png(dir + "/%s.png" % id)
		A.base2.get_image().save_png(dir + "/%s_2.png" % id)
		for i in A.alas.size():
			A.alas[i].tex.get_image().save_png(dir + "/%s_ala%d.png" % [id, i])
		for g in A.giros:
			g.tex.get_image().save_png(dir + "/%s_giro.png" % id)
		printerr(id, " ", Time.get_ticks_msec() - t0, " ms")
	get_tree().quit()
