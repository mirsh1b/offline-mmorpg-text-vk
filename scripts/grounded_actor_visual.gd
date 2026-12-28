extends RefCounted
## Grounded rendering only. Actual fitted user raster / authored foot anchor,
## no Game/Combat or target logic. The position of a visible sole is aligned
## to its own arena floor coordinate; visual lean pivots around that sole.
const Painterly=preload("res://scripts/ability_painterly_fx.gd")
const Art=preload("res://scripts/art.gd")
static var _sole_cache:Dictionary={}

class ContactShadow extends Node2D:
	var span:float=92.0
	var shielded:bool=false
	var selected:bool=false
	var side_color:Color=Color("688e98")
	var mass:bool=false
	func set_flags(shield:bool,selection:bool,alive:bool)->void:
		if shielded!=shield or selected!=selection:shielded=shield;selected=selection;queue_redraw()
		modulate.a=1.0 if alive else .26
	func _draw()->void:
		Painterly.stamp(self,"smoke",Vector2(0,0),Vector2(span,span*.21),0.0,Color("17202b"),.66 if mass else .73)
		Painterly.stamp(self,"smoke",Vector2(0,0),Vector2(span*.57,span*.10),0.0,Color("0c1016"),.74)
		if selected:Painterly.stamp(self,"brush",Vector2(0,2),Vector2(span*.68,span*.12),0.0,side_color,.72)
		if shielded:Painterly.stamp(self,"smoke",Vector2(0,1),Vector2(span*.98,span*.22),0.0,Color("a2e3ec"),.25)

# For hero poses use the existing measured anatomical anchor, then find the
# real opaque bottom near it (avoid a wide sword or wing outside the foot
# region). For actual enemy/defender rasters use the real opaque bottom of
# the fitted image, not its nominal texture box or an assumed character size.
static func measure(sprite:Sprite2D,actor:Dictionary,size:int,pose:String)->Dictionary:
	if not is_instance_valid(sprite) or sprite.texture==null:return {"offset":Vector2.ZERO,"alpha":0.0,"source":"missing"}
	var tex:Texture2D=sprite.texture
	var key:String="%d:%s:%d"%[tex.get_instance_id(),pose,size]
	var local:Vector2
	var alpha:float=0.0;var source:String=""
	if _sole_cache.has(key):
		var cached:Dictionary=_sole_cache[key];local=cached.offset;alpha=float(cached.alpha);source=str(cached.source)
	else:
		var im:Image=tex.get_image()
		if im==null or im.is_empty():return {"offset":Painterly.foot_offset(sprite,actor,size,pose),"alpha":0.0,"source":"anchor_only"}
		if im.is_compressed():im.decompress()
		var used:Rect2i=im.get_used_rect()
		if not used.has_area():return {"offset":Painterly.foot_offset(sprite,actor,size,pose),"alpha":0.0,"source":"anchor_only"}
		var layout:Dictionary=_art_layout(actor,size,pose,sprite)
		var left:int=used.position.x;var right:int=used.end.x;var top:int=maxi(used.position.y,used.end.y-maxi(6,roundi(used.size.y*.16)));var bottom:int=used.end.y
		var expected_x:float=float(used.get_center().x)
		if not layout.is_empty():
			expected_x=float(layout.get("body_x_canvas",size*.5));var expected_y:float=float(layout.get("feet_y",size*.96))
			var body_h:float=float(layout.get("visible_body_h",size*.75))
			left=maxi(used.position.x,floori(expected_x-maxf(22.0,body_h*.58)))
			right=mini(used.end.x,ceili(expected_x+maxf(22.0,body_h*.58)))
			top=maxi(used.position.y,floori(expected_y-maxf(12.0,body_h*.11)))
			bottom=mini(used.end.y,ceili(expected_y+maxf(4.0,body_h*.026))+1)
		# Find the lowest genuinely opaque sole row; the x center is the
		# mean of the foot silhouette, not a random transparent box edge.
		var lowest:int=-1;var l:int=0;var hi:int=0;var amax:float=0.0
		for y in range(bottom-1,top-1,-1):
			var row_left:int=right;var row_right:int=left-1
			for x in range(left,right):
				var a:float=im.get_pixel(x,y).a
				if a>=.42:row_left=mini(row_left,x);row_right=maxi(row_right,x);amax=maxf(amax,a)
			if row_right>=row_left:
				lowest=y;l=row_left;hi=row_right;break
		if lowest<0:
			# Honest fallback: the actual authored/alpha bounding foot is
			# still used but QA reports it as unverified, never fake alpha.
			local=Painterly.foot_offset(sprite,actor,size,pose)
			if sprite.flip_h:local.x=-local.x
			if sprite.flip_v:local.y=-local.y
			source="anchor_only"
		else:
			# Anatomical x keeps the body/weapon alignment stable between
			# authored hero poses. The y coordinate is measured opaque sole.
			var center:float=expected_x if not layout.is_empty() else float(l+hi)*.5
			local=Vector2(center,float(lowest)+1.0)-tex.get_size()*.5
			alpha=amax;source="authored_opaque_sole" if not layout.is_empty() else "raster_opaque_sole"
		if _sole_cache.size()>=128:_sole_cache.erase(_sole_cache.keys()[0])
		_sole_cache[key]={"offset":local,"alpha":alpha,"source":source}
	if sprite.flip_h:local.x=-local.x
	if sprite.flip_v:local.y=-local.y
	return {"offset":local,"alpha":alpha,"source":source}

static func _art_layout(actor:Dictionary,size:int,pose:String,sprite:Sprite2D)->Dictionary:
	if bool(actor.get("is_enemy",false)):return {}
	var data:Dictionary=Art.hero_render_layout(actor,size,int(actor.get("avatar",0)),pose)
	return data if not data.is_empty() and Vector2(data.get("canvas_size",Vector2i.ZERO))==sprite.texture.get_size() else {}

static func set_lean(sprite:Sprite2D,angle:float)->void:
	if not is_instance_valid(sprite) or not sprite.has_meta("ground_floor") or not sprite.has_meta("foot_offset"):return
	# Atomic pose pivot in the Tween method, not per-frame redrawing from
	# a stale parent position. No sprite deformation or scale stretch.
	sprite.rotation=angle
	var foot:Vector2=Vector2(sprite.get_meta("foot_offset"))
	var offset:Vector2=Vector2(foot.x*sprite.scale.x,foot.y*sprite.scale.y).rotated(angle)
	sprite.position=Vector2(sprite.get_meta("ground_floor"))-offset

static func plant(sprite:Sprite2D,actor:Dictionary,size:int,pose:String,floor:Vector2)->void:
	var measured:Dictionary=measure(sprite,actor,size,pose)
	sprite.set_meta("ground_pose",pose)
	sprite.set_meta("foot_offset",measured.offset)
	sprite.set_meta("foot_alpha",measured.alpha)
	sprite.set_meta("foot_source",measured.source)
	sprite.set_meta("ground_floor",floor)
	set_lean(sprite,sprite.rotation)
	sprite.set_meta("base_y",sprite.position.y)

static func replant(sprite:Sprite2D,actor:Dictionary,size:int,pose:String)->void:
	plant(sprite,actor,size,pose,Vector2(sprite.get_meta("ground_floor",Vector2.ZERO)))

static func attach_shadow(body:Node2D,span:float,side:Color,mass:bool=false)->ContactShadow:
	Painterly.prepare()
	var shadow:=ContactShadow.new();shadow.name="GroundContactShadow";shadow.span=span;shadow.side_color=side;shadow.mass=mass
	# First child at same z as its sprite, drawn behind the actor, inherits
	# all real body position animation and never gets stranded on the floor.
	body.add_child(shadow);body.move_child(shadow,0)
	return shadow

static func sync_shadow(body:Node2D,sprites:Array,shielded:bool,selected:bool,alive:bool)->void:
	if not is_instance_valid(body):return
	var shadow:ContactShadow=body.get_node_or_null("GroundContactShadow") as ContactShadow
	if shadow==null:return
	var total:=Vector2.ZERO;var n:int=0
	for sprite in sprites:
		if not is_instance_valid(sprite) or not sprite.has_meta("foot_offset"):continue
		if alive and sprite.modulate.a<=.15:continue
		total+=sprite.transform*Vector2(sprite.get_meta("foot_offset"));n+=1
	if n==0 and not sprites.is_empty() and is_instance_valid(sprites[0]) and sprites[0].has_meta("foot_offset"):
		var first:Sprite2D=sprites[0];total=first.transform*Vector2(first.get_meta("foot_offset"));n=1
	if n>0:shadow.position=total/float(n)+Vector2(0,.8)
	shadow.set_flags(shielded,selected,alive)

static func planted_error(sprite:Sprite2D)->float:
	if not is_instance_valid(sprite) or not sprite.has_meta("foot_offset") or not sprite.has_meta("ground_floor"):return INF
	return (sprite.transform*Vector2(sprite.get_meta("foot_offset"))).distance_to(Vector2(sprite.get_meta("ground_floor")))
