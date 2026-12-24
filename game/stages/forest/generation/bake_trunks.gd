extends RefCounted
## Reads the saved GPU instance buffers. Must run with a graphics renderer.
const Route = preload("res://stages/forest/route3d.gd")
const Catalog = preload("res://stages/stage_catalog.gd")
const TrunkData = preload("res://stages/forest/course/trunk_data.gd")


static func bake(forest: Node3D, id := 0) -> bool:
	var points := PackedVector3Array()
	var origins := PackedVector2Array()
	for metre in range(Route.FIRST, int(Catalog.length_m(id)) + 33):
		var p: Vector3 = Route.frame(float(metre), id).origin
		origins.append(Vector2(p.x, p.z))
	_collect(forest, forest, origins, points, id)
	return save(points, id)


static func save(points: PackedVector3Array, id: int) -> bool:
	var path := "res://stages/%s/course/trunks.tres" % ("forest" if id == 0 else "rain")
	var data = TrunkData.new()
	data.trunks = points
	var result := ResourceSaver.save(data, path)
	if result != OK:
		push_error("Could not save trunk collision data (%d)" % result)
		return false
	print("Saved %d trunk contacts for stage %d" % [points.size(), id])
	return true


static func _collect(node: Node, root: Node3D, origins: PackedVector2Array, points: PackedVector3Array, id: int) -> void:
	if node is MultiMeshInstance3D and (node.name.begins_with("Pines_") or node.name.begins_with("Birches_")):
		var multi: MultiMesh = node.multimesh
		var local_to_forest: Transform3D = root.global_transform.affine_inverse() * node.global_transform
		var radius_base := 0.22 if node.name.begins_with("Pines_") else 0.15
		for i in range(multi.instance_count):
			var transform: Transform3D = local_to_forest * multi.get_instance_transform(i)
			var world := Vector2(transform.origin.x, transform.origin.z)
			var nearest := INF
			var best_m := 0.0
			for j in range(origins.size() - 1):
				var segment := origins[j + 1] - origins[j]
				var t := clampf((world - origins[j]).dot(segment) / segment.length_squared(), 0.0, 1.0)
				var d := world.distance_squared_to(origins[j] + segment * t)
				if d < nearest:
					nearest = d
					best_m = float(Route.FIRST + j) + t
			if nearest <= 21.0 * 21.0:
				var frame: Transform3D = Route.frame(best_m, id)
				var lateral := (transform.origin - frame.origin).dot(frame.basis.x)
				var scale := maxf(transform.basis.x.length(), transform.basis.z.length())
				points.append(Vector3(best_m, lateral, radius_base * scale))
	for child: Node in node.get_children():
		_collect(child, root, origins, points, id)
