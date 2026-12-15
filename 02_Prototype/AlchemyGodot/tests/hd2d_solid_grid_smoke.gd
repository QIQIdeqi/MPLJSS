extends SceneTree
## Reference precision test for the mesh-side voxel line-of-sight mask.
## Cast from outside. Include end points in empty air, cavities and solids,
## along each principal axis as well as oblique camera rays.
const GRID := preload("res://scripts/hd2d/solid_grid.gd")
const VOX := preload("res://scripts/hd2d/voxel.gd")
var misses := 0
var mismatches := 0
var total := 0
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 8843
	for id in ["regions/elder", "village/apothecary", "village/gate", "village/rotor",
			"village/southbridge_rails", "regions/watchtower", "common/fir_far"]:
		_compare(id)
	print("SOLID_GRID rays=",total," holes=",misses," mismatches=",mismatches)
	quit(int(mismatches > 0 or misses < 500 or total < 10000))


func _compare(id: String) -> void:
	var mesh := VOX.mesh(id)
	var grid := GRID.new(mesh)
	var tree := mesh.generate_triangle_mesh()
	var box := mesh.get_aabb()
	var blocked := 0
	var holes := 0
	for i in 2000:
		var u := Vector3(rng.randf(),rng.randf(),rng.randf())
		var v := u if i % 2 else Vector3(rng.randf(),rng.randf(),rng.randf())
		var axis := i % 3
		var start := -1.0 if i % 4 < 2 else 2.0
		u[axis] = start
		if i % 5:
			v[axis] = 1.0 - start
		var a := box.position + u * box.size
		var b := box.position + v * box.size
		var hit: Variant = box.intersects_segment(a,b)
		if hit == null:
			continue
		var expected := not tree.intersect_segment(a,b).is_empty()
		var actual := grid.blocks(hit,b)
		if actual != expected:
			if mismatches < 5:
				push_error("%s ray %s to %s expected %s got %s" % [id,a,b,expected,actual])
			mismatches += 1
		total += 1
		if expected:
			blocked += 1
		else:
			holes += 1
	misses += holes
	if holes == 0 or blocked == 0:
		push_error("Insufficient rays for " + id)
		mismatches += 1
	print(id," | blocked=",blocked," clear=",holes)
