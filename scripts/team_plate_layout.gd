extends RefCounted
## Pure presentation geometry. Reserve unobstructed nameplate boxes against the
## real fitted, transformed actor silhouettes; keep preferred slots wherever
## they remain clear. Nothing here changes an actor's identity or combat row.
var _used_rect_cache:Dictionary={}

func visible_sprite_bounds(sprite:Sprite2D,stage:Node2D)->Rect2:
	if not is_instance_valid(sprite) or not sprite.is_visible_in_tree() or sprite.texture==null:return Rect2()
	var tex:Texture2D=sprite.texture
	var key:int=tex.get_instance_id()
	var used:Rect2
	if _used_rect_cache.has(key):used=_used_rect_cache[key]
	else:
		var image:Image=tex.get_image()
		if image==null or image.is_empty():return Rect2()
		if image.is_compressed():image.decompress()
		used=Rect2(image.get_used_rect())
		# Bounded per-view cache of real used pixel rectangles (not nominal
		# transparent texture padding). A new committed pose gets a new entry.
		if _used_rect_cache.size()>=256:_used_rect_cache.erase(_used_rect_cache.keys()[0])
		_used_rect_cache[key]=used
	if not used.has_area():return Rect2()
	var texture_extent:Vector2=tex.get_size()
	if sprite.flip_h:used.position.x=texture_extent.x-used.end.x
	if sprite.flip_v:used.position.y=texture_extent.y-used.end.y
	used.position+=sprite.offset
	if sprite.centered:used.position-=texture_extent*.5
	var xf:Transform2D=stage.global_transform.affine_inverse()*sprite.global_transform
	return xf*used

static func _clear(box:Rect2,occupied:Array[Rect2],safe:Rect2,margin:float)->bool:
	if not safe.encloses(box.grow(1.0)):return false
	for obstacle:Rect2 in occupied:
		if box.grow(margin).intersects(obstacle):return false
	return true

static func _candidate(box:Rect2,origin:Vector2,safe:Rect2)->Rect2:
	var p:Vector2=origin.clamp(safe.position+Vector2.ONE*2.0,safe.end-box.size-Vector2.ONE*2.0)
	return Rect2(p,box.size)

static func place(preferred:Dictionary,bodies:Dictionary,safe:Rect2,active:Array=[],margin:float=3.0)->Dictionary:
	var placed:Dictionary={}
	var occupied:Array[Rect2]=[]
	for obstacle:Rect2 in bodies.values():
		if obstacle.has_area():occupied.append(obstacle)
	# Preferred slots are reserved first. A relocated plate must never
	# steal a stable unobstructed name from its neighbour.
	var pending:Array=[]
	var ordered:Array=preferred.keys()
	for id in active:
		if ordered.has(id):ordered.erase(id);ordered.push_front(id)
	for id in ordered:
		var box:Rect2=preferred[id]
		box=_candidate(box,box.position,safe)
		if _clear(box,occupied,safe,margin):
			placed[id]=box;occupied.append(box)
		else:pending.append(id)
	for id in pending:
		var base:Rect2=preferred[id]
		var body:Rect2=bodies.get(id,Rect2(base.get_center(),Vector2.ONE))
		var anchors:Array[Vector2]=[
			Vector2(base.position.x,body.position.y-base.size.y-7.0),
			Vector2(base.position.x,body.end.y+7.0),
			Vector2(body.position.x-base.size.x-7.0,body.get_center().y-base.size.y*.5),
			Vector2(body.end.x+7.0,body.get_center().y-base.size.y*.5)
		]
		# Try nearby free space first. Horizontal shifts are penalized so
		# the actor/label relationship is easy to follow, even in recovery.
		var best:Rect2=Rect2()
		var cost:float=INF
		for center:Vector2 in anchors:
			for dx:float in [0.0,-16.0,16.0,-32.0,32.0,-64.0,64.0]:
				for dy:float in [0.0,-12.0,12.0,-24.0,24.0,-48.0,48.0]:
					var trial:Rect2=_candidate(base,center+Vector2(dx,dy),safe)
					var shift:Vector2=trial.position-base.position
					var score:float=Vector2(shift.x*1.34,shift.y).length_squared()
					if score>=cost or not _clear(trial,occupied,safe,margin):continue
					best=trial;cost=score
		if not best.has_area():
			# Dense and extreme wing layouts can exhaust all nearby slots.
			# Search an actual free rectangle rather than paint over a body.
			var stride:float=12.0 if preferred.size()<=12 else 24.0
			for y in range(ceili(safe.position.y)+2,floori(safe.end.y-base.size.y)-1,int(stride)):
				for x in range(ceili(safe.position.x)+2,floori(safe.end.x-base.size.x)-1,int(stride)):
					var shift:Vector2=Vector2(x,y)-base.position
					var score:float=Vector2(shift.x*1.34,shift.y).length_squared()
					if score>=cost:continue
					var trial:=Rect2(Vector2(x,y),base.size)
					if not _clear(trial,occupied,safe,margin):continue
					best=trial;cost=score
		# If pathological density exhausts the space, the exact actor is
		# still selectable and hover-inspectable, never assigned a false or
		# overlapping name. Normal 2v2/5v5/30v30 retain every plate.
		placed[id]=best
		if best.has_area():occupied.append(best)
	return placed

static func geometry(side:int,depth:int,col:int,row_count:int,count:int)->Vector3:
	# Two camera-depth lanes for ordinary 5v5. Within each genuine rank,
	# the rear camera lane has its label above the body and the foreground
	# lane has room beneath the planted feet, not on the rear actor's face.
	var rank_x:float=[388.0,247.0,105.0][depth]
	var y:float=312.0
	var size:float=140.0
	if count==2:
		rank_x=374.0 if depth==0 else 145.0
		y=359.0 if depth==0 else 281.0
		size=157.0 if depth==0 else 140.0
	elif row_count==2:
		y=254.0 if col==0 else 369.0
		size=125.0 if col==0 else 149.0
	elif row_count>2:
		y=252.0+float(col)*117.0/maxf(1.0,row_count-1)
		size=clampf(110.0+(y-252.0)*.20,110.0,133.0)
	var offset:float=(y-312.0)*.10
	var x:float=rank_x+offset
	return Vector3(x if side==0 else 960.0-x,y,size)
