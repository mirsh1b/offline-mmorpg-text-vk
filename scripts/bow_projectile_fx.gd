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

# Only the deliberate, non-mass manual solo basic shot opts into this
# measured-tip variant. Existing legacy/mass/automatic arrow art stays put.
const MEASURED_DRAW:=.20
const MEASURED_FLIGHT:=.30
const MEASURED_REPLY_GAP:=.12

static func make_measured(from:Vector2,to:Vector2)->Node2D:
	var arrow:=Node2D.new();arrow.name="RealArcherProjectile";arrow.position=from;arrow.rotation=(to-from).angle();arrow.z_index=8
	arrow.set_meta("measured_arrow_tip",true)
	# One authentic-looking fletched shaft, in native geometry. The tip is
	# exactly local zero, so the real measured landing is its head, not its
	# centre or a forward polygon beyond the verified contact/clearance.
	var wake:=Line2D.new();wake.name="FlightWake"
	wake.points=PackedVector2Array([Vector2(-61,0),Vector2(-42,0),Vector2(-30,0)])
	wake.width=2.7;wake.antialiased=true
	var fade:=Gradient.new();fade.offsets=PackedFloat32Array([0.0,.62,1.0]);fade.colors=PackedColorArray([Color(.75,.89,.87,0),Color(.77,.90,.91,.26),Color(.99,.88,.59,.65)])
	wake.gradient=fade;wake.modulate.a=0.0;arrow.add_child(wake)
	var shaft:=Line2D.new();shaft.name="Shaft";shaft.points=PackedVector2Array([Vector2(-38,0),Vector2(-5,0)])
	shaft.width=2.5;shaft.default_color=Color("9a6f42");shaft.antialiased=true;arrow.add_child(shaft)
	var ridge:=Line2D.new();ridge.name="ShaftRidge";ridge.points=PackedVector2Array([Vector2(-36,-.63),Vector2(-5,-.63)])
	ridge.width=.95;ridge.default_color=Color("f1d0a0");ridge.antialiased=true;arrow.add_child(ridge)
	var feather:=Polygon2D.new();feather.name="Fletching"
	feather.polygon=PackedVector2Array([Vector2(-38,0),Vector2(-42,-3.7),Vector2(-32,-2.5),Vector2(-27,0),Vector2(-32,2.5),Vector2(-42,3.7)])
	feather.vertex_colors=PackedColorArray([Color("a4b7b4"),Color("dedfca"),Color("94aaa9"),Color("e9dec2"),Color("8c9fa0"),Color("c7d2ca")]);arrow.add_child(feather)
	var tip:=Polygon2D.new();tip.name="ArrowTip"
	tip.polygon=PackedVector2Array([Vector2.ZERO,Vector2(-8,-3.3),Vector2(-6,0),Vector2(-8,3.3)])
	tip.vertex_colors=PackedColorArray([Color("f4f3e5"),Color("b8d2dc"),Color("74878d"),Color("d4e1dd")]);arrow.add_child(tip)
	return arrow

static func progress_measured(arrow:Node2D,u:float)->void:
	if not arrow.has_meta("measured_arrow_tip"):return
	var wake:Line2D=arrow.get_node_or_null("FlightWake") as Line2D
	# Wake starts only once the real shaft has left the bow and dissipates
	# before the tip lands. It is light, not another simultaneous shaft.
	if is_instance_valid(wake):wake.modulate.a=smoothstep(.04,.31,u)*(1.0-smoothstep(.71,1.0,u))
