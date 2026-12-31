extends SceneTree
## Turns the boxing animations (a GLB made in Meshy on our own boxer) into
## art/boxing_moves.res, keeping only the clips and bones the game uses.
## Run: godot --headless --path . --script tools/import_moves.gd -- <file.glb>

const KEEP := {"jab": "jab", "cross": "cross", "step_back_alt": "step_back"}


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(OS.get_cmdline_user_args()[0], state) != OK:
		push_error("can't read that file")
		quit(1)
		return
	var scene := doc.generate_scene(state, 60.0)
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var lib := AnimationLibrary.new()
	for from in KEEP:
		var a := player.get_animation(from)
		var out := Animation.new()
		out.length = a.length
		for t in a.get_track_count():
			var bone := String(a.track_get_path(t).get_concatenated_subnames()).trim_prefix("mixamorig_").trim_prefix("mixamorig:")
			var kind := a.track_get_type(t)
			var wanted := kind == Animation.TYPE_ROTATION_3D or (kind == Animation.TYPE_POSITION_3D and bone == "Hips")
			if not wanted or bone.contains("Middle") or bone.contains("Toe"):
				continue
			var n := out.add_track(kind)
			out.track_set_path(n, NodePath(".:" + bone))
			for k in a.track_get_key_count(t):
				out.track_insert_key(n, a.track_get_key_time(t, k), a.track_get_key_value(t, k))
		lib.add_animation(KEEP[from], out)
		print(KEEP[from], " ", out.length, " s, ", out.get_track_count(), " tracks")
	ResourceSaver.save(lib, "res://art/boxing_moves.res", ResourceSaver.FLAG_COMPRESS)
	scene.free()
	quit()
