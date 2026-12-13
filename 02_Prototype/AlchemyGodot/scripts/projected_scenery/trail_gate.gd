extends "res://scripts/projected_scenery/painted_batch.gd"
## Wilds boss frame only. Mark the two jambs and lintel in the source
## illustration. Never paint the centre over the live encounter portal.
const RAY := preload("res://scripts/projected_scenery/card_geometry.gd").REFERENCE_RAY


func from_card(card: Sprite3D) -> Dictionary:
	texture = card.texture
	if texture.get_size() == Vector2(341,217):
		_rows(card,[0,58,86,116,225,254,280,341],[
			[[0,0,0,0,0,0,0,0],[4,10,12,12,12,12,10,4]],
			[[21,21,21,21,21,21,21,21],[13,23,27,27,27,27,23,13]],
			[[40,40,40,40,40,40,40,40],[8,12,11,2,2,11,12,8]],
			[[89,64,82,89,89,82,64,89],[7,4,6,-9,-9,6,4,7]],
			[[127,99,110,127,127,110,99,127],[0,24,22,-8,-8,22,24,0]],
			[[191,188,188,191,191,188,188,191],[2,12,14,-3,-3,14,12,2]],
			[[217,217,217,217,217,217,217,217],[0,0,0,0,0,0,0,0]],
		])
	return recipe()


func _rows(card:Sprite3D, columns:Array, rows:Array) -> void:
	var ray := card.basis.inverse()*RAY*card.basis.y.length()
	var last := PackedVector3Array()
	var last_uv := PackedVector2Array()
	for row:Array in rows:
		var line := PackedVector3Array()
		var uv := PackedVector2Array()
		for x in columns.size():
			var pixel := Vector2(columns[x],row[0][x])
			var pos := (pixel-texture.get_size()*.5)*Vector2(1,-1)+card.offset
			line.append((Vector3(pos.x,pos.y,0)+ray*float(row[1][x]))*card.pixel_size)
			uv.append(pixel)
			# The Wilds frame reuses only the painted jambs and lintel;
			# the existing encounter portal supplies the entire inner glow.
			if x==4 and pixel.y>40:
				continue
			if x>0 and not last.is_empty():
				face(last[x-1],last[x],line[x],line[x-1],last_uv[x-1],last_uv[x],uv[x],uv[x-1])
		last = line
		last_uv = uv
