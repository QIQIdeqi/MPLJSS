extends "res://scripts/projected_scenery/world_projection.gd"
## Village-only conservative sightline broad phase. The existing exact voxel
## ray/triangle test and fade curve remain the sole narrow-phase authority.
var _cache:Dictionary={}
var _audit:=OS.get_environment("GREYFORD_SIGHT_AUDIT")=="1"
var rejected:int=0
var exact_rays:int=0
var mismatch:int=0

func update(eye:Vector3,feet:Vector3,height:float,delta:float)->void:
	if delta<=0.:return
	var mid:=feet+Vector3.UP*height*.54
	var samples:Array[Vector3]=[feet+Vector3.UP*height*.84,mid+Vector3.LEFT*.12,mid+Vector3.RIGHT*.12]
	var solid:Array[Vector3]=[samples[0],samples[1],samples[2],feet+Vector3.UP*height*.36,feet+Vector3.UP*height*.14,feet+Vector3.UP*height*.58]
	# Every eye -> sample segment is contained in this box. Growing it makes
	# edge contact and camera on an axis conservative, including negative scale.
	var hull:=AABB(eye,Vector3.ZERO).expand(feet).expand(feet+Vector3.UP*height).grow(.15)
	for g in mesh_groups:
		var close:=true
		if is_instance_valid(g.anchor):
			var key:=g.get_instance_id()
			if not _cache.has(key):
				_cache[key]={"dynamic":g.has_method("include_part"),"pose":g.anchor.global_transform,"bounds":(g.anchor.global_transform*g._bounds).grow(.005)}
			var rec:Dictionary=_cache[key]
			# Joint groups may have an independently turning/hidden rear member.
			if not rec.dynamic:
				var pose:=g.anchor.global_transform
				if pose!=rec.pose:
					rec.pose=pose;rec.bounds=(pose*g._bounds).grow(.005)
				close=hull.intersects(rec.bounds)
		if close:
			exact_rays+=1
			g.group_fade.update(g.blocks(eye,solid if g.has_voxels() else samples),delta)
		else:
			rejected+=1
			if _audit and g.blocks(eye,solid if g.has_voxels() else samples):
				mismatch+=1
				push_error("Greyford sight broad phase rejected a real blocker: "+str(g.anchor.get_path()))
			if g.group_fade.coverage<1.0:g.group_fade.update(false,delta)
	for piece in objects:
		if not is_instance_valid(piece):continue
		var blocked:=piece.occludes and piece.global_position.distance_squared_to(feet)<25.0 and piece.blocks(eye,samples)
		piece.group_fade.update(blocked,delta)
