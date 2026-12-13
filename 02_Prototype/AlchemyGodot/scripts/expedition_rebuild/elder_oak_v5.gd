extends "res://scripts/projected_scenery/mesh_occluder.gd"
## One grouped occluder for authored front/root strips and a painted top.
## Card alpha, not the full support rectangle, determines coverage.
const FRONT := preload("res://art/oak.png")
const TOP := preload("res://art/expedition_rebuild/painted_wilds/elder_oak_canopy_top.png")
const CARD := preload("res://scripts/projected_scenery/card_object.gd")
const ROOT_AT := 484.0
const WIDTH := 5.42
var pieces: Array[CARD] = []
# Four immutable templates, shared across all streamed trees. Only mount() on
# the main thread calls sheet(); no material or per-tree state is cached here.
static var _recipes := {}


func mount(parent: Node3D, projection, mark: Dictionary, unit: float) -> void:
	anchor = Node3D.new()
	anchor.name = "ElderOak"
	anchor.position = Vector3(mark.center.x,0.0,mark.center.y)*unit
	anchor.scale = Vector3.ONE*(unit/.01)
	anchor.set_meta("source_kind",mark.kind)
	anchor.set_meta("ground_support_points",PackedVector2Array([mark.center]))
	parent.add_child(anchor)
	group_fade.occluded_coverage = projection.occluded_coverage
	assemble(anchor,projection)
	projection.mesh_groups.append(self)


func blocks(eye: Vector3, samples: Array[Vector3]) -> bool:
	if not is_instance_valid(anchor) or not anchor.is_visible_in_tree():
		return false
	var inverse := anchor.global_transform.affine_inverse()
	var start := inverse * eye
	for sample in samples:
		if _bounds.intersects_segment(start,inverse*sample) != null:
			for part in pieces:
				if part.blocks(eye,samples):
					return true
			break
	return false


# Rows are (source image Y, world height, depth, wing setback).
# Adjacent strips share row/UV anchors. No visible primitive or body geometry.
static func _recipe(texture: Texture2D, rows: Array, width: float, normal: Vector3) -> Dictionary:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var triangles := PackedInt32Array()
	var normals := PackedVector3Array()
	var columns := 25 if texture==TOP else 9
	for y in rows.size():
		var row: Vector4 = rows[y]
		for x in columns:
			var u := float(x)/(columns-1)
			var wing := absf(u*2.0-1.0)
			var height := row.y
			if texture==TOP:
				var phase := row.x*.005
				height -= 1.03*wing*wing+.09*sin(u*16.0)+.1*cos(u*21.0+phase)
				height += .05*sin(u*47.0+phase*2.0)+.03*cos(u*84.0-phase)
			vertices.append(Vector3((u-.5)*width,height,row.z-row.w*wing*wing))
			uvs.append(Vector2(u,row.x/texture.get_height()))
			normals.append(normal)
			if x > 0 and y > 0:
				var d := vertices.size()-1
				var a := d-columns-1
				triangles.append_array([a,a+1,d,a,d,d-1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return {"mesh":mesh,"vertices":vertices,"uvs":uvs,"indices":triangles}


func sheet(parent: Node3D, projection, texture: Texture2D, label: String,
		rows: Array, width: float, normal: Vector3) -> void:
	if not _recipes.has(label):
		_recipes[label] = _recipe(texture,rows,width,normal)
	var source := Sprite3D.new()
	source.name = label+"Source"
	source.texture = texture
	source.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(source)
	var material: ShaderMaterial = projection.village_material(source,&"canopy")
	material.set_shader_parameter("preserve_painted_lighting",true)
	var part := CARD.new()
	part.name = label
	parent.add_child(part)
	part.group_fade = group_fade
	part.build(source,_recipes[label],
		projection.geometry.image_for(texture),material,projection.shadow_for(texture),
		&"canopy",&"material_card_opacity",true)
	_bounds = part.art.get_aabb() if pieces.is_empty() else _bounds.merge(part.art.get_aabb())
	_parts.append(part.art)
	pieces.append(part)


func assemble(parent: Node3D, projection) -> void:
	var heel := Vector4(433,.07,0.0,0.0)
	var fork := Vector4(331,1.20,.11,.16)
	sheet(parent,projection,FRONT,"Roots",[heel,Vector4(ROOT_AT,.024,.72,.42),
		Vector4(512,.024,.94,.5)],WIDTH,Vector3.UP)
	sheet(parent,projection,FRONT,"Trunk",[fork,Vector4(385,.60,.02,.04),heel],WIDTH,Vector3.BACK)
	sheet(parent,projection,FRONT,"CrownFront",[Vector4(0,4.3,-.42,.36),Vector4(96,3.54,.49,.8),
		Vector4(190,2.55,.87,1.08),Vector4(264,1.91,.52,.95),fork],WIDTH,Vector3.BACK)
	var rows := []
	for i in 21:
		var v := float(i)/20.0
		var r := (v-.53)*2.0
		rows.append(Vector4(v*TOP.get_height(),3.80-1.05*r*r,lerpf(-2.64,2.20,v),0))
	sheet(parent,projection,TOP,"CrownTop",rows,5.70,Vector3.UP)
