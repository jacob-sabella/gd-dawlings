extends SceneTree
## Writes the Godot Engine's licence and the copyright of every library inside it, for a release to ship beside the
## game (Godot's MIT licence asks for its notice in every copy). From the engine itself, so it matches the build:
##   godot --headless --path . -s tools/engine_licence.gd -- build/linux/GODOT_LICENSE.txt


func _init() -> void:
	var out := PackedStringArray([Engine.get_license_text(), "", "Third-party parts of the Godot Engine:", ""])
	for part in Engine.get_copyright_info():
		out.append(String(part["name"]))
		for piece in part["parts"]:
			for owner in piece["copyright"]:
				out.append("  Copyright %s" % owner)
			out.append("  Licence: %s" % piece["license"])
		out.append("")
	var licences: Dictionary = Engine.get_license_info()
	for name in licences:
		out.append("---- %s ----" % name)
		out.append(String(licences[name]))
		out.append("")
	var args := OS.get_cmdline_user_args()
	var file := FileAccess.open(args[0], FileAccess.WRITE) if not args.is_empty() else null
	if file == null:
		printerr("engine_licence: give the file to write after --")
		quit(1)
		return
	file.store_string("\n".join(out))
	file.close()
	quit()
