extends SceneTree
## CPU-side probe of the same prepared payloads and incremental attach stages
## used by V5. Work on the worker path and work mounting a visible frame are
## timed separately. This deliberately makes no claims about GPU frame rate.
const TERRAIN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const ART := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
const SEED := 26

class Host extends Node3D:
	var field: Node2D
	var camera: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	var host := Host.new()
	root.add_child(host)
	var targets := {"plain": Vector2i.ZERO}
	for y in range(-5,6):
		for x in range(-5,6):
			var key := Vector2i(x,y)
			var biome := TERRAIN.biome_at(SEED, key)
			if biome == "valley" and posmod(hash([SEED, key, "high-bridge"]),2) == 0:
				biome = "canyon"
			if not targets.has(biome):
				targets[biome] = key
	for name: String in targets:
		var before := Time.get_ticks_usec()
		var chunk := TERRAIN.generate(SEED, targets[name])
		var gen := Time.get_ticks_usec() - before
		before = Time.get_ticks_usec()
		var data := ART.prepare_ground(chunk, 0.01)
		var prep := Time.get_ticks_usec() - before
		for pass_index in 2:
			var painter := ART.new()
			var payload := data.duplicate()
			payload.marks = data.marks.duplicate()
			var scene := painter.begin_chunk(host, chunk, 0.01, payload)
			var done := false
			var phases := PackedInt64Array()
			phases.resize(8)
			var total := 0
			var calls := 0
			while not done:
				var index := painter._phase
				before = Time.get_ticks_usec()
				done = painter.paint_next()
				var cost := Time.get_ticks_usec() - before
				phases[index] = maxi(cost, phases[index])
				total += cost
				calls += 1
			var triangles := 0
			var meshes := scene.find_children("*","MeshInstance3D",true,false)
			var batches := scene.find_children("*","MultiMeshInstance3D",true,false)
			for prop: MeshInstance3D in meshes:
				if prop.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and prop.mesh is ArrayMesh:
					triangles += floori(prop.mesh.surface_get_array_index_len(0) / 3.0)
			for cluster: MultiMeshInstance3D in batches:
				if cluster.multimesh.mesh is ArrayMesh:
					triangles += floori(cluster.multimesh.mesh.surface_get_array_index_len(0) / 3.0) * cluster.multimesh.instance_count
			before = Time.get_ticks_usec()
			scene.free()
			var release := Time.get_ticks_usec() - before
			print("REGION_US ", name, " pass=", pass_index, " data=", gen, " prep=", prep,
					" max_per_phase=", phases, " attach_sum=", total, " calls=", calls,
					" release=", release, " meshes=", meshes.size(), " batches=", batches.size(), " triangles=", triangles)
			await process_frame
	host.free()
	quit(int(targets.size() != 7))
