extends Node2D
## Visual check: builds the world and saves screenshots to user://screenshots/ (see README).
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 res://tests/godot/render_world.tscn
var world: IsoWorld
var cam: Camera2D
var player: Player
var shots: Array = []

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var d: Dictionary = Level1Layout.data()
	world = IsoWorld.new()
	add_child(world)
	world.build(d)
	player = Player.new()
	player.world = world
	player.setup(d["spawn"], {"coat": Color(0.62, 0.5, 0.34), "pants": Color(0.2, 0.2, 0.26), "skin": Color(0.85, 0.7, 0.55), "hair": Color(0.2, 0.12, 0.08), "accent": Color(0.8, 0.2, 0.2), "hat": "fedora"})
	player.z_index = world.depth_for(player.gpos)
	world.add_child(player)
	for n in d["npcs"]:
		var npc := Npc.new()
		npc.suspect_id = n["id"]
		npc.player = player
		npc.setup(n["pos"], n["outfit"], n["face"])
		npc.z_index = world.depth_for(npc.gpos)
		world.add_child(npc)
	for it in d["interactables"]:
		var m := InteractMarker.new()
		m.lift = it["lift"]
		m.position = Iso.to_screen(it["pos"])
		m.done = (it["id"] == "camera_log")
		world.marker_layer.add_child(m)
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	# shots: [name, camera center (grid), zoom, player pos]
	shots = [
		["overview", Vector2(14, 8.5), 0.62, Vector2(13.5, 13.2)],
		["gallery", Vector2(13.5, 6.0), 1.25, Vector2(13.0, 7.4)],
		["security", Vector2(4.5, 5.0), 1.25, Vector2(3.4, 4.2)],
		["storage_corridor", Vector2(23.5, 5.0), 1.0, Vector2(22.0, 5.5)],
		["entrance", Vector2(8.0, 14.0), 1.1, Vector2(8.0, 14.6)],
	]
	_run()

func _run() -> void:
	for s in shots:
		player.set_gpos(s[3])
		player.z_index = world.depth_for(player.gpos)
		world.update_fade(player.gpos, 10.0)
		cam.position = Iso.to_screen(s[1]) + Vector2(0, -40)
		cam.zoom = Vector2(s[2], s[2])
		for i in 4:
			await get_tree().process_frame
		var img: Image = get_viewport().get_texture().get_image()
		img.save_png("user://screenshots/%s.png" % s[0])
		print("saved ", s[0], " ", img.get_size())
	get_tree().quit()
