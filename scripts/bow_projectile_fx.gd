extends RefCounted
## Stylized fantasy replay arrow. This is purely a visual for an actual
## Combat attack/miss event; no aim, damage, RNG or simulation is calculated.
const Art=preload("res://scripts/art.gd")
static var _mask_bounds:Dictionary={}

static func origin(stage:Node2D,sprite:Sprite2D,actor:Dictionary,size:int,fallback:Vector2)->Vector2:
	if not is_instance_valid(sprite) or not is_instance_valid(stage):return fallback
	var mask:Texture2D=Art.weapon_mask(actor,size,int(actor.get("avatar",0)),"attack")
	if mask==null:return fallback
	var key:=mask.get_instance_id();var r:Rect2i
	if _mask_bounds.has(key):r=_mask_bounds[key]
	else:
		var image:Image=mask.get_image()
		if image==null or image.is_empty():return fallback
		r=image.get_used_rect()
		if _mask_bounds.size()>=128:_mask_bounds.erase(_mask_bounds.keys()[0])
		_mask_bounds[key]=r
	if not r.has_area():return fallback
	# The exact authored bow/arrow mask is fitted with the identical body
	# transform. Start at its forward edge, respecting real horizontal flip.
	var local:=Vector2(float(r.end.x)-2.0,float(r.position.y)+float(r.size.y)*.5)-mask.get_size()*.5
	if sprite.flip_h: local.x=-local.x
	if sprite.flip_v: local.y=-local.y
	return stage.to_local(sprite.to_global(local))

static func make(from:Vector2,to:Vector2,crit:bool,mass:bool=false)->Node2D:
	var arrow:=Node2D.new();arrow.name="RealArcherProjectile";arrow.position=from;arrow.rotation=(to-from).angle();arrow.z_index=22 if mass else 8
	# One physically legible feathered arrow; the node origin stays at
	# the same measured flight endpoint. A taper behind it is light only.
	var length:=18.0 if mass else 32.0
	var width:float=1.6 if mass else 2.4
	var trail:=Line2D.new()
	trail.points=PackedVector2Array([Vector2(-length*1.72,0),Vector2(-length*.55,0)])
	trail.width=width*.75
	trail.antialiased=true
	var gradient:=Gradient.new()
	gradient.colors=PackedColorArray([Color(1.0,.90,.63,0.0),Color(.88,.96,1.0,.44)])
	trail.gradient=gradient
	arrow.add_child(trail)
	var feather:=Polygon2D.new()
	feather.polygon=PackedVector2Array([Vector2(-length-1,0),Vector2(-length-3,-width*1.4),Vector2(-length+6,-width*.88),Vector2(-length+9,0),Vector2(-length+6,width*.88),Vector2(-length-3,width*1.4)])
	feather.color=Color("dfd3a4") if crit else Color("c9d6d5")
	arrow.add_child(feather)
	var shaft:=Line2D.new()
	shaft.points=PackedVector2Array([Vector2(-length,0),Vector2(-4,0)])
	shaft.width=width
	shaft.default_color=Color("fff0a3") if crit else Color("f4e3bf")
	shaft.antialiased=true
	arrow.add_child(shaft)
	var head:=Polygon2D.new()
	head.polygon=PackedVector2Array([Vector2(5,0),Vector2(-5,-width*1.8),Vector2(-3,0),Vector2(-5,width*1.8)])
	head.vertex_colors=PackedColorArray([Color("fff6d8"),Color("c2d7e5"),Color("899cae"),Color("f0eee3")])
	arrow.add_child(head)
	return arrow
