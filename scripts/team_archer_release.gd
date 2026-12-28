extends RefCounted
## Presentation-only measured bow/landing geometry, using the existing fitted
## user-approved draw raster and weapon mask. No additional weapon art, target
## selection, damage, prediction, Combat/Game or random numbers. A missing
## opaque source/target is unverified rather than a guessed arrow.
const Art=preload("res://scripts/art.gd")
const ARCHER_SKILLS:={"Выстрел из лука":"arrow","Прицельный выстрел":"aim_arrow","Град стрел":"volley_arrow"}
const DRAW_SECONDS:=.08
const FLIGHT_SECONDS:=.16
const WHIFF_CLEARANCE:=44.0 # conservative actual forward effect/arrow envelope
static var _bow_anchors:Dictionary={}
static var _raster_cache:Dictionary={}

static func named(cue:Dictionary,row:Dictionary)->bool:
	return bool(cue.get("direct",false)) and cue.get("kind") in ["attack","miss"] and row.get("class_id")=="archer" and ARCHER_SKILLS.has(cue.get("skill")) and ARCHER_SKILLS[cue["skill"]]==cue.get("style") and cue.get("actor")!=cue.get("target")

static func _raster(texture:Texture2D)->Dictionary:
	if texture==null:return {}
	var key:int=texture.get_instance_id()
	if _raster_cache.has(key):return _raster_cache[key]
	var im:Image=texture.get_image()
	if im==null or im.is_empty():return {}
	if im.is_compressed():im.decompress()
	var used:Rect2i=im.get_used_rect()
	if not used.has_area():return {}
	var entry:Dictionary={"image":im,"used":used}
	if _raster_cache.size()>=8:_raster_cache.erase(_raster_cache.keys()[0])
	_raster_cache[key]=entry
	return entry

static func _point(stage:Node2D,sprite:Sprite2D,local_value:Vector2)->Vector2:
	var local:Vector2=local_value
	if sprite.flip_h:local.x=-local.x
	if sprite.flip_v:local.y=-local.y
	return stage.to_local(sprite.to_global(local))

static func _alpha_at(stage:Node2D,sprite:Sprite2D,point:Vector2)->float:
	if not is_instance_valid(stage) or not is_instance_valid(sprite) or sprite.texture==null:return -1.0
	var entry:Dictionary=_raster(sprite.texture)
	if entry.is_empty():return -1.0
	var im:Image=entry.image;var local:Vector2=sprite.to_local(stage.to_global(point))
	if sprite.flip_h:local.x=-local.x
	if sprite.flip_v:local.y=-local.y
	local+=sprite.texture.get_size()*.5
	var px:=Vector2i(floori(local.x),floori(local.y))
	return im.get_pixelv(px).a if Rect2i(Vector2i.ZERO,im.get_size()).has_point(px) else 0.0

# Same real opaque bow-mask rule as the verified solo named release: closest
# actual pixel in the forward fitted-mask strip, not a transparent midpoint.
static func draw_origin(stage:Node2D,sprite:Sprite2D,row:Dictionary,size:int)->Dictionary:
	if not is_instance_valid(stage) or not is_instance_valid(sprite) or sprite.texture==null or row.get("class_id")!="archer":return {}
	var skin:int=int(row.get("avatar",0))
	if not Art.has_pose(row,"attack",skin) or sprite.texture!=Art.sprite_pose(row,"attack",size,skin):return {}
	var mask:Texture2D=Art.weapon_mask(row,size,skin,"attack")
	if mask==null or mask.get_size()!=sprite.texture.get_size():return {}
	var key:int=mask.get_instance_id();var entry:Dictionary
	if _bow_anchors.has(key):entry=_bow_anchors[key]
	else:
		var raster:Dictionary=_raster(mask)
		if raster.is_empty():return {}
		var im:Image=raster.image;var used:Rect2i=raster.used
		var desired:=Vector2(used.end.x-1,used.get_center().y)
		var left:int=maxi(used.position.x,used.end.x-maxi(2,roundi(used.size.x*.17)))
		var best:Vector2=Vector2.ZERO;var best_alpha:float=0.0;var score:float=INF
		for pass_index in 2:
			var scan_left:int=left if pass_index==0 else used.position.x
			for y in range(used.position.y,used.end.y):
				for x in range(scan_left,used.end.x):
					var alpha:float=im.get_pixel(x,y).a
					if alpha<.44:continue
					var sample:=Vector2(x+.5,y+.5);var distance:float=sample.distance_squared_to(desired)
					if distance<score:score=distance;best=sample;best_alpha=alpha
			if best_alpha>=.44:break
		if best_alpha<.44:return {}
		entry={"local":best-mask.get_size()*.5,"alpha":best_alpha}
		if _bow_anchors.size()>=96:_bow_anchors.erase(_bow_anchors.keys()[0])
		_bow_anchors[key]=entry
	return {"point":_point(stage,sprite,entry.local),"alpha":entry.alpha}

# Nearest real opaque front contour around the target's actual rendered torso
# band. No made-up contact if art is absent/transparent or too vertical.
static func _contact(stage:Node2D,sprite:Sprite2D,desired:Vector2,direction:Vector2)->Dictionary:
	if not is_instance_valid(stage) or not is_instance_valid(sprite) or sprite.texture==null or absf(direction.x)<.001:return {}
	var entry:Dictionary=_raster(sprite.texture)
	if entry.is_empty():return {}
	var im:Image=entry.image;var used:Rect2i=entry.used
	var requested:Vector2=sprite.to_local(stage.to_global(desired))
	if sprite.flip_h:requested.x=-requested.x
	if sprite.flip_v:requested.y=-requested.y
	requested+=sprite.texture.get_size()*.5
	var row:int=clampi(roundi(requested.y),used.position.y,used.end.y-1)
	var scan_right:bool=(direction.x>0.0)==sprite.flip_h
	var x_start:int=used.end.x-1 if scan_right else used.position.x
	var x_end:int=used.position.x-1 if scan_right else used.end.x
	var step:int=-1 if scan_right else 1
	var best:Vector2=Vector2.ZERO;var best_alpha:float=0.0;var best_score:float=INF
	for y in range(maxi(used.position.y,row-22),mini(used.end.y,row+23)):
		for x in range(x_start,x_end,step):
			var alpha:float=im.get_pixel(x,y).a
			if alpha<.44:continue
			var candidate:Vector2=_point(stage,sprite,Vector2(x+.5,y+.5)-sprite.texture.get_size()*.5)
			var score:float=2.6*absf(candidate.y-desired.y)+.22*absf(candidate.x-desired.x)
			if score<best_score:best_score=score;best=candidate;best_alpha=alpha
			break
	return {"point":best,"alpha":best_alpha} if best_alpha>=.44 else {}

# Conservative full alpha>0 bounding rectangle projected along the actual
# travel vector, not assumed horizontal. Works with mirrored/depth actors.
static func clearance(stage:Node2D,sprite:Sprite2D,from:Vector2,direction:Vector2)->float:
	if not is_instance_valid(stage) or not is_instance_valid(sprite) or sprite.texture==null or direction.is_zero_approx():return -INF
	var entry:Dictionary=_raster(sprite.texture)
	if entry.is_empty():return -INF
	var used:Rect2i=entry.used;var edge:float=INF
	for corner in [Vector2(used.position),Vector2(used.end.x,used.position.y),Vector2(used.position.x,used.end.y),Vector2(used.end)]:
		var p:Vector2=_point(stage,sprite,corner-sprite.texture.get_size()*.5)
		edge=minf(edge,p.dot(direction))
	return edge-from.dot(direction)

static func landing(stage:Node2D,target:Sprite2D,from:Vector2,desired:Vector2,miss:bool,movement_margin:float)->Dictionary:
	var direction:Vector2=(desired-from).normalized()
	if direction.is_zero_approx():return {}
	if not miss:
		var point:Dictionary=_contact(stage,target,desired,direction)
		if point.is_empty() or from.distance_to(Vector2(point.point))<6.0:return {}
		var actual:Vector2=Vector2(point.point)
		return {"to":actual,"alpha":point.alpha,"direction":(actual-from).normalized(),"clearance":0.0,"miss":false}
	var gap:float=clearance(stage,target,from,direction)-WHIFF_CLEARANCE-maxf(0.0,movement_margin)
	if not is_finite(gap) or gap<8.0:return {} # no plausible clear shaft here; only actual miss label
	var end:Vector2=from+direction*gap
	var alpha:float=_alpha_at(stage,target,end);var clear:float=clearance(stage,target,end,direction)
	if alpha<0.0 or alpha>=.01 or clear<WHIFF_CLEARANCE-.1:return {}
	return {"to":end,"alpha":alpha,"direction":direction,"clearance":clear,"miss":true}

static func flight_clear(stage:Node2D,target:Sprite2D,point:Vector2,direction:Vector2)->bool:
	# A target moving into a committed whiff cannot acquire a fake arrow hit.
	# Bounds are cached real texture alpha; this check changes visibility only.
	return clearance(stage,target,point,direction)>=WHIFF_CLEARANCE-.1
static func impact_verified(stage:Node2D,target:Sprite2D,anchors:Dictionary)->bool:
	if anchors.is_empty():return false
	var alpha:float=_alpha_at(stage,target,anchors.to)
	if bool(anchors.miss):return alpha>=0.0 and alpha<.01 and flight_clear(stage,target,anchors.to,anchors.direction)
	# A different concurrent pose may leave the recorded graphic endpoint
	# transparent. Suppress the impact flourish, NOT any actual HP/raw label.
	return alpha>=.44
