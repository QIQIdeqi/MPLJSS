extends "res://scripts/projected_scenery/painted_batch.gd"
## Convert entire wayside clusters to painted cutouts, not one object per nail.
## Local +X follows the road. Both axes of a turned cluster have visible artwork.
const WOODS := preload("res://art/expedition_rebuild/painted_wilds/forest_salvage.png")
const FENCE := preload("res://art/village_v2/se_env_redraw/fence_seg.png")
const CRATES := preload("res://art/village_v2/se_env_redraw/crates.png")
var _floor_at: Callable
var _rng := RandomNumberGenerator.new()


func paint(anchor:Node3D, projection, kind:String, size:Vector2, floor_at:Callable, stamp:int) -> void:
	_floor_at = floor_at
	_rng.seed = stamp
	texture = WOODS
	match kind:
		"fence":
			texture = FENCE
			_fence(size.x,size.y)
		"crate_stack":
			texture = CRATES
			_stack(size.x,size.y)
		"wall":
			_wall(size.x,size.y)
		"stump":
			_stump(size)
		"logs":
			_logs(size)
		_:
			push_warning("No painted recipe for " + kind)
			return
	var card := Sprite3D.new()
	card.name = "TrailInk"
	card.texture = texture
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	anchor.add_child(card)
	projection.project(card,kind,null,false,true,recipe())


func _foot(x:float,z:float) -> Vector3:
	return Vector3(x,_floor_at.call(x,z),z)


func _fence(length:float,depth:float) -> void:
	# Rails are the open, transparent centre of the painting. Cut faces
	# use the unbroken timber strips in that same atlas, never a box proxy.
	var bays := maxi(3,roundi(length/.83))
	var dx := minf(.061,depth*.27)
	var dz := minf(.067,depth*.32)
	var last := Vector3.ZERO
	for i in bays+1:
		var x := lerpf(-length*.5+dx,length*.5-dx,float(i)/bays)
		var base := _foot(x,0)
		var h := _rng.randf_range(.50,.57)
		var top := base + Vector3.UP*h
		var a := top+Vector3(-dx,0,-dz)
		var b := top+Vector3(dx,0,-dz)
		var c := top+Vector3(dx,0,dz)
		var d := top+Vector3(-dx,0,dz)
		var down := Vector3.DOWN*(h+.018)
		patch(d,c,c+down,d+down,Rect2(6,3,16,52))
		patch(a,b,b+down,a+down,Rect2(96,3,15,52))
		for edge in [[a,d],[c,b]]:
			patch(edge[0],edge[1],edge[1]+down,edge[0]+down,Rect2(7,4,14,50))
		patch(a,b,c,d,Rect2(8,1,12,6))
		if i:
			var lip := Vector3.BACK*dz*.62
			var rise := Vector3.UP*.41
			var drop := Vector3.UP*.15
			for sign_z in [-1,1]:
				var off:Vector3 = lip*sign_z
				patch(last+rise+off,base+rise+off,base+drop+off,last+drop+off,Rect2(23,12,70,35))
			for y:float in [.41,.253]:
				var up := Vector3.UP*y
				patch(last+up-lip,base+up-lip,base+up+lip,last+up+lip,Rect2(25,14,66,6))
		last = base


func _stack(length:float,depth:float) -> void:
	var nx := maxi(1,roundi(length/.51))
	var nz := maxi(1,roundi(depth/.49))
	var cell := Vector2(length/nx,depth/nz)
	for z in nz:
		for x in nx:
			var foot := _foot((x+.5)*cell.x-length*.5,(z+.5)*cell.y-depth*.5)
			var h := _rng.randf_range(.31,.41)
			_crate(foot,cell*.49,h)
			if (x+2*z)%3==1 and nx*nz>2:
				_crate(foot+Vector3(.017,h,-.017),cell*.34,h*.66)


func _crate(base:Vector3,half:Vector2,h:float) -> void:
	# Map the actual lid, dark front and light side of the uppermost crate.
	var top := base+Vector3.UP*h
	var a := top+Vector3(-half.x,0,-half.y)
	var b := top+Vector3(half.x,0,-half.y)
	var c := top+Vector3(half.x,0,half.y)
	var d := top+Vector3(-half.x,0,half.y)
	var down := Vector3.DOWN*(h+.01)
	face(a,b,c,d,Vector2(103,1),Vector2(166,26),Vector2(101,54),Vector2(36,28))
	for edge in [[d,c],[b,a]]:
		face(edge[0],edge[1],edge[1]+down,edge[0]+down,Vector2(36,28),Vector2(101,54),Vector2(101,112),Vector2(37,85))
	for edge in [[c,b],[a,d]]:
		face(edge[0],edge[1],edge[1]+down,edge[0]+down,Vector2(101,54),Vector2(166,26),Vector2(164,82),Vector2(101,112))


func _wall(length:float,depth:float) -> void:
	var p := _foot(-length*.5,0)
	var q := _foot(length*.5,0)
	var rise := Vector3.UP*.31
	var lip := Vector3.BACK*depth*.48
	patch(p+rise-lip,q+rise-lip,q+rise+lip,p+rise+lip,Rect2(30,850,566,57))
	for sign_z in [-1,1]:
		var edge:Vector3 = lip*sign_z
		patch(p+rise+edge,q+rise+edge,q+edge-Vector3.UP*.026,p+edge-Vector3.UP*.026,Rect2(27,900,572,157))
	for end_pt in [p,q]:
		patch(end_pt+rise-lip,end_pt+rise+lip,end_pt+lip,end_pt-lip,Rect2(467,898,125,152))


func _stump(size:Vector2) -> void:
	# The cut surface is elliptical in the illustration; move its near
	# edge with the bark, holding the roots at the gameplay footprint.
	var w := size.x*.57
	var z := size.y*.43
	var rows := [Vector3(153,.23,-z),Vector3(242,.23,0),Vector3(322,.23,z*.63),
		Vector3(396,.096,z*.72),Vector3(520,-.024,z)]
	for j in rows.size()-1:
		var a:Vector3 = rows[j]
		var b:Vector3 = rows[j+1]
		patch(Vector3(-w,a.y,a.z),Vector3(w,a.y,a.z),Vector3(w,b.y,b.z),
			Vector3(-w,b.y,b.z),Rect2(56,a.x,514,b.x-a.x))


func _logs(size:Vector2) -> void:
	for i in 4:
		var r := size.y*(.16 if i<3 else .15)
		var half := size.x*(.49 if i%2==0 else .45)
		var z := size.y*((i-1)*.33 if i<3 else -.15)
		var lift := Vector3.UP*r*(1.0 if i<3 else 2.88)
		var left := _foot(-half,z)+lift
		var right := _foot(half,z)+lift
		# Separate painted cut ends keep logs legible along the line of sight.
		for end_pt in [left,right]:
			patch(end_pt+Vector3(0,r,-r),end_pt+Vector3(0,r,r),end_pt+Vector3(0,-r,r),
				end_pt+Vector3(0,-r,-r),Rect2(750,750,379,379))
		var top := Vector3.UP*r
		var lip := Vector3.BACK*r
		patch(left+top-lip,right+top-lip,right+top+lip,left+top+lip,Rect2(676,240,493,92))
		for sign_z in [-1,1]:
			var side:Vector3 = lip*sign_z
			patch(left+side+top,right+side+top,right+side-top,left+side-top,Rect2(666,317,520,98))
