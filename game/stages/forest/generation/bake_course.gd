extends SceneTree
## Rebuilds the editable forest scenes from the route and procedural source.

const TrunkBaker = preload("res://stages/forest/generation/bake_trunks.gd")
const Generator = preload("res://stages/forest/generation/stage3d.gd")
const GROUP_NAMES := {
	"terrain": "Terrain",
	"road": "RoadAndVerge",
	"water": "RiversAndFords",
	"vegetation": "Forest",
	"roadside": "RoadsideProps",
	"bridge": "Bridge",
	"barn": "RedBarn",
	"start_gate": "StartGate",
	"finish_gate": "FinishGate",
}


func _initialize() -> void:
	call_deferred("_bake")


func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Bake with a graphics renderer so foliage instance buffers are saved.")
		quit(1)
		return
	var requested := OS.get_cmdline_user_args()
	for id in range(2):
		if not requested.is_empty() and str(id) not in requested:
			continue
		if not _bake_stage(id):
			quit(1)
			return
	quit(0)


func _bake_stage(id: int) -> bool:
	var base := "res://stages/%s/course/" % ("forest" if id == 0 else "rain")
	var output := ProjectSettings.globalize_path(base)
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		push_error("Could not create the course output directory.")
		return false
	var source := Generator.new()
	source.stage_id = id
	root.add_child(source)
	var groups := {}
	for file: String in GROUP_NAMES:
		var group := Node3D.new()
		group.name = GROUP_NAMES[file]
		groups[file] = group
		source.add_child(group)
	for node: Node in source.get_children():
		if node in groups.values():
			continue
		var key := _group_key(String(node.name))
		if key in ["barn", "start_gate", "finish_gate"]:
			var marker := node as Node3D
			var group: Node3D = groups[key]
			group.transform = marker.transform
			for part: Node in marker.get_children():
				part.reparent(group)
			marker.free()
		else:
			node.reparent(groups[key])

	var composed := Node3D.new()
	composed.name = "Course"
	root.add_child(composed)
	for file: String in GROUP_NAMES:
		var group: Node3D = groups[file]
		group.name = GROUP_NAMES[file]
		var placement := group.transform
		group.transform = Transform3D.IDENTITY
		_set_owners(group, group)
		var path := base + file + ".scn"
		if not _save(group, path):
			return false
		var piece := (ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate() as Node3D
		composed.add_child(piece)
		piece.owner = composed
		piece.transform = placement
	var ok := _save(composed, base + "course.tscn")
	if ok:
		ok = TrunkBaker.save(source.generated_trunks, id)
	source.free()
	composed.free()
	return ok


func _set_owners(parent: Node, owner_node: Node) -> void:
	for child: Node in parent.get_children():
		child.owner = owner_node
		_set_owners(child, owner_node)


func _save(scene_root: Node3D, path: String) -> bool:
	var scene := PackedScene.new()
	var result := scene.pack(scene_root)
	if result == OK:
		result = ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS)
	if result != OK:
		push_error("Could not save %s (%d)" % [path, result])
		return false
	print("Saved ", path)
	return true


func _group_key(label: String) -> String:
	if label == "RedBarn":
		return "barn"
	if label == "Start":
		return "start_gate"
	if label == "Finish":
		return "finish_gate"
	if label.begins_with("Terrain_"):
		return "terrain"
	if label.begins_with("Bridge"):
		return "bridge"
	if label.begins_with("Road_") or label.begins_with("Verges_") or label.begins_with("TimingStripe_"):
		return "road"
	if label.begins_with("Water_") or label.begins_with("River") or label.begins_with("FordStakes_"):
		return "water"
	if label.begins_with("Pines_") or label.begins_with("Birches_") or label.begins_with("ObstaclePine_") or label.begins_with("RoadGrass_"):
		return "vegetation"
	return "roadside"
