extends RefCounted
## Original, deterministic brush-stamped presentation prototype. Uses only
## actual sprite transforms and existing weapon masks; never Game, Combat,
## RNG, future events, target prediction, damage or status computation.
## Fifteen verified direct class styles, separately recorded statuses and
## truthful passive accents. Solo opt-in only; team/manual unchanged.
const Art=preload("res://scripts/art.gd")
const BLADES=["steel_slice","guard_cut","quick_blade","hidden_blade","shadow_cut","great_swing","cleave","blood_rush"]
const ARCHER=["arrow","aim_arrow","volley_arrow"]
const RANGED=["arcane_orb","fire_wave","arcane_bolt","arrow","aim_arrow","volley_arrow"]
const STYLES=["steel_slice","shield_bash","guard_cut","quick_blade","hidden_blade","shadow_cut","arcane_orb","fire_wave","arcane_bolt","great_swing","cleave","blood_rush","arrow","aim_arrow","volley_arrow"]
const STATUSES=["guard_on","guard_off","shield_on","phase_shield","shield_off","shadow_on","shadow_off","rage_on","rage_off","mark","stun","bleed","burn","wither","fade","heal","reflect","forfeit","dot","status"]
const TEX_SIZE=96
static var _stamps:Dictionary={}
static var _anchors:Dictionary={}
static var _contact_images:Dictionary={}

static func enabled(cue:Dictionary)->bool:
	return bool(cue.get("painterly",false)) and bool(cue.get("direct",false)) and str(cue.get("style","")) in STYLES

static func status_enabled(cue:Dictionary)->bool:
	return bool(cue.get("painterly_status",false)) and not bool(cue.get("direct",false)) and str(cue.get("style","")) in STATUSES

# Reusable textured brush masks. Smooth translucent edges and fixed irregular
# grain are authored analytically; no SVG rings, external image assets or RNG.
# Only four small RGBA stamps, created once per process; no per-event texture.
static func _stamp_texture(kind:String)->Texture2D:
	if _stamps.has(kind):return _stamps[kind]
	var image:Image=Image.create_empty(TEX_SIZE,TEX_SIZE,false,Image.FORMAT_RGBA8)
	for iy in TEX_SIZE:
		for ix in TEX_SIZE:
			var x:float=(float(ix)+.5)/float(TEX_SIZE)*2.0-1.0
			var y:float=(float(iy)+.5)/float(TEX_SIZE)*2.0-1.0
			var angle:float=atan2(y,x)
			# Low-frequency irregular contour only, NOT a repeating grain
			# lattice. Opaque centers preserve contrast over painted stone.
			var warp:float=.073*sin(angle*5.0+.45)+.045*sin(angle*9.0-.85)+.027*sin(x*9.0+y*7.0)
			var d:float=Vector2(x,y).length()+warp
			var alpha:float=0.0
			match kind:
				"brush":
					# Tapered painterly stroke, smooth feather edge and solid ridge.
					var u:float=clampf((x+1.0)*.5,0.0,1.0)
					var envelope:float=maxf(.035,pow(maxf(0.0,sin(PI*u)),.63)*(.60+.19*u))
					var bend:float=.105*sin(u*TAU*.86+.3)+.075*sin(u*8.0+.5)
					d=absf(y-bend)/envelope+.055*sin(u*19.0+angle*3.0)
					alpha=(1.0-smoothstep(.52,1.02,d))*(1.0-smoothstep(.88,1.0,absf(x)))
				"flame":
					# A curved flame front and three trailing tongues. Smooth unions
					# of distinct tapered silhouettes, solid inner color, no grid.
					var u:float=clampf((x+1.0)*.5,0.0,1.0)
					var core_env:float=maxf(.025,pow(maxf(0.0,sin(PI*u)),.68)*(.41+.38*u))
					var core_bend:float=.085*sin(u*7.0+.2)-.04*sin(u*12.0)
					var core_d:float=absf(y-core_bend)/core_env
					alpha=1.0-smoothstep(.55,1.03,core_d)
					for j in 3:
						var shift:float=[-.19,.06,-.07][j]
						var v:float=clampf(u+shift,0.0,1.0)
						var shape:float=pow(maxf(0.0,sin(PI*v)),.72)
						var sign_v:float=-1.0 if j%2==0 else 1.0
						var tongue_y:float=sign_v*(.31+.21*sin(v*PI*1.3+float(j)))*shape+.12*sin(v*8.3+float(j)*2.1)
						var width:float=maxf(.016,shape*(.15+.09*v))
						var tongue:float=(1.0-smoothstep(.43,1.0,absf(y-tongue_y)/width))*shape
						alpha=maxf(alpha,tongue)
					alpha*=1.0-smoothstep(.84,1.0,maxf(absf(x),absf(y)))
				"spark":
					d=Vector2(x,y*2.7).length()+.035*sin(x*8.0)
					alpha=1.0-smoothstep(.38,1.0,d)
				_: # soft ambient smoke / contact shadow; no outlines
					alpha=pow(maxf(0.0,1.0-smoothstep(.04,1.02,d)),1.18)
			alpha*=1.0-smoothstep(.90,1.0,maxf(absf(x),absf(y)))
			image.set_pixel(ix,iy,Color(1.0,1.0,1.0,clampf(alpha,0.0,1.0)))
	var texture:Texture2D=ImageTexture.create_from_image(image)
	_stamps[kind]=texture
	return texture

static func prepare()->void:
	for kind in ["brush","flame","spark","smoke"]:_stamp_texture(kind)

static func stamp(layer:CanvasItem,kind:String,at:Vector2,size:Vector2,angle:float,tint:Color,alpha:float)->void:
	if alpha<=.005 or size.x<=0.0 or size.y<=0.0:return
	layer.draw_set_transform(at,angle,Vector2.ONE)
	layer.draw_texture_rect(_stamp_texture(kind),Rect2(-size*.5,size),false,Color(tint,clampf(alpha,0.0,1.0)))
	layer.draw_set_transform(Vector2.ZERO)

# Geometry uses the same fitted actual raster mask as the approved pose and
# glow, not an assumed screen-center origin. Cache a measured point per mask
# and anchor kind, not per event. No extra actor or weapon is drawn.
static func weapon_anchor(stage:Node2D,sprite:Sprite2D,actor:Dictionary,size:int,pose:String,mode:String,fallback:Vector2)->Dictionary:
	if not is_instance_valid(stage) or not is_instance_valid(sprite) or sprite.texture==null:return {"point":fallback,"alpha":0.0,"source":"unverified"}
	var mask:Texture2D=Art.weapon_mask(actor,size,int(actor.get("avatar",0)),pose)
	if mask==null or mask.get_size()!=sprite.texture.get_size():return {"point":fallback,"alpha":0.0,"source":"unverified"}
	var key:String="%d:%s"%[mask.get_instance_id(),mode]
	var measured:Dictionary
	if _anchors.has(key):measured=_anchors[key]
	else:
		var im:Image=mask.get_image()
		if im==null or im.is_empty():return {"point":fallback,"alpha":0.0,"source":"unverified"}
		if im.is_compressed():im.decompress()
		var used:Rect2i=im.get_used_rect()
		if not used.has_area():return {"point":fallback,"alpha":0.0,"source":"unverified"}
		var top:int=used.position.y
		var bottom:int=mini(used.end.y,used.position.y+maxi(2,roundi(used.size.y*.18))) if mode=="staff" else used.end.y
		var left:int=used.position.x if mode=="staff" else maxi(used.position.x,used.end.x-maxi(2,roundi(used.size.x*.17)))
		# Choose a reference inside the forward strip, then snap to a real
		# opaque fitted-mask pixel. A centroid itself can be transparent
		# between disjoint daggers/bow segments, so never return it as proof.
		var total:float=0.0;var accum:=Vector2.ZERO
		for y in range(top,bottom):
			for x in range(left,used.end.x):
				var alpha:float=im.get_pixel(x,y).a
				if alpha>=.44:accum+=Vector2(x+.5,y+.5)*alpha;total+=alpha
		var desired:Vector2=accum/total if total>0.0 else Vector2(used.end.x-1,used.get_center().y)
		if mode=="bow":desired=Vector2(used.end.x-1,used.get_center().y)
		var best:Vector2=desired;var best_alpha:float=0.0;var score:float=INF
		for pass_index in 2:
			var scan_top:int=top if pass_index==0 else used.position.y
			var scan_bottom:int=bottom if pass_index==0 else used.end.y
			var scan_left:int=left if pass_index==0 else used.position.x
			for y in range(scan_top,scan_bottom):
				for x in range(scan_left,used.end.x):
					var alpha:float=im.get_pixel(x,y).a
					if alpha<.44:continue
					var point:=Vector2(x+.5,y+.5);var distance:float=point.distance_squared_to(desired)
					if distance<score:score=distance;best=point;best_alpha=alpha
			if best_alpha>=.44:break
		if best_alpha<.44:return {"point":fallback,"alpha":0.0,"source":"unverified"}
		measured={"local":best-mask.get_size()*.5,"alpha":best_alpha}
		if _anchors.size()>=96:_anchors.erase(_anchors.keys()[0])
		_anchors[key]=measured
	var local:Vector2=measured.local
	if sprite.flip_h:local.x=-local.x
	if sprite.flip_v:local.y=-local.y
	return {"point":stage.to_local(sprite.to_global(local)),"alpha":float(measured.alpha),"source":"weapon_mask"}

static func weapon_point(stage:Node2D,sprite:Sprite2D,actor:Dictionary,size:int,pose:String,mode:String,fallback:Vector2)->Vector2:
	return weapon_anchor(stage,sprite,actor,size,pose,mode,fallback).point

# The authored hero's anatomical foot anchor is authoritative for wide
# attack poses. Enemy/other rasters instead supply their real lowest alpha
# contour. Store sprite-local offset so a child contact shadow follows the
# same animated transform every frame, including a mirrored actor.
static func foot_offset(sprite:Sprite2D,actor:Dictionary,size:int,pose:String)->Vector2:
	if not is_instance_valid(sprite) or sprite.texture==null:return Vector2.ZERO
	var tex:Texture2D=sprite.texture
	var local:Vector2
	var layout:Dictionary=Art.hero_render_layout(actor,size,int(actor.get("avatar",0)),pose) if not bool(actor.get("is_enemy",false)) else {}
	if not layout.is_empty() and Vector2(layout.get("canvas_size",Vector2i.ZERO))==tex.get_size():
		local=Vector2(float(layout.get("body_x_canvas",size*.5)),float(layout.get("feet_y",size*.96)))-tex.get_size()*.5
	else:
		var key:String="foot:%d"%tex.get_instance_id()
		if _anchors.has(key):local=_anchors[key]
		else:
			var im:Image=tex.get_image()
			if im==null or im.is_empty():return Vector2(0,tex.get_height()*.42)
			if im.is_compressed():im.decompress()
			var used:Rect2i=im.get_used_rect()
			if not used.has_area():return Vector2(0,tex.get_height()*.42)
			var row_start:int=maxi(used.position.y,used.end.y-maxi(2,roundi(used.size.y*.07)))
			var foot_left:int=used.end.x;var foot_right:int=used.position.x;var bottom:int=row_start
			for y in range(row_start,used.end.y):
				for x in range(used.position.x,used.end.x):
					if im.get_pixel(x,y).a>.28:
						foot_left=mini(foot_left,x);foot_right=maxi(foot_right,x);bottom=maxi(bottom,y)
			var center_x:float=float(foot_left+foot_right)*.5 if foot_right>=foot_left else float(used.get_center().x)
			local=Vector2(center_x,bottom)-tex.get_size()*.5
			if _anchors.size()>=96:_anchors.erase(_anchors.keys()[0])
			_anchors[key]=local
	if sprite.flip_h:local.x=-local.x
	if sprite.flip_v:local.y=-local.y
	return local

# Actual opaque front contour nearest the requested blade-height, using the
# same normalized texture and mirror transform as the visible opponent.
# Limit the scan to a short row band; store at most eight real raster copies.
static func _raster_entry(tex:Texture2D)->Dictionary:
	if tex==null:return {}
	var key:int=tex.get_instance_id()
	if _contact_images.has(key):return _contact_images[key]
	var raster:Image=tex.get_image()
	if raster==null or raster.is_empty():return {}
	if raster.is_compressed():raster.decompress()
	var bounds:Rect2i=raster.get_used_rect()
	if not bounds.has_area():return {}
	var entry:Dictionary={"image":raster,"used":bounds}
	if _contact_images.size()>=8:_contact_images.erase(_contact_images.keys()[0])
	_contact_images[key]=entry
	return entry

static func silhouette_contact(stage:Node2D,sprite:Sprite2D,desired:Vector2,facing:float)->Dictionary:
	if not is_instance_valid(stage) or not is_instance_valid(sprite) or sprite.texture==null:return {"point":desired,"alpha":0.0}
	var tex:Texture2D=sprite.texture
	var entry:Dictionary=_raster_entry(tex)
	if entry.is_empty():return {"point":desired,"alpha":0.0}
	var im:Image=entry.image;var used:Rect2i=entry.used
	var requested:Vector2=sprite.to_local(stage.to_global(desired))
	if sprite.flip_h:requested.x=-requested.x
	if sprite.flip_v:requested.y=-requested.y
	requested+=tex.get_size()*.5
	var row:int=clampi(roundi(requested.y),used.position.y,used.end.y-1)
	var scan_right:bool=(facing>0.0)==sprite.flip_h
	var x_start:int=used.end.x-1 if scan_right else used.position.x
	var x_end:int=used.position.x-1 if scan_right else used.end.x
	var step:int=-1 if scan_right else 1
	var best:Vector2=desired;var best_alpha:float=0.0;var best_score:float=INF
	for y in range(maxi(used.position.y,row-22),mini(used.end.y,row+23)):
		for x in range(x_start,x_end,step):
			var a:float=im.get_pixel(x,y).a
			if a<.44:continue
			var local:Vector2=Vector2(x+.5,y+.5)-tex.get_size()*.5
			if sprite.flip_h:local.x=-local.x
			if sprite.flip_v:local.y=-local.y
			var candidate:Vector2=stage.to_local(sprite.to_global(local))
			var score:float=2.6*absf(candidate.y-desired.y)+.22*absf(candidate.x-desired.x)
			if score<best_score:best_score=score;best=candidate;best_alpha=a
			break # first genuinely opaque pixel on the actor-facing row
	return {"point":best,"alpha":best_alpha}

# Deterministic near miss on the attacker-facing side, outside the entire
# actual projected opaque raster bounds. Conservative 44px clearance covers
# the FULL forward envelope of the warm plume/arrow/whiff brush, not just
# their centerline; melee leaves additional clearance. No hit flash.
static func miss_endpoint(stage:Node2D,sprite:Sprite2D,desired:Vector2,facing:float)->Dictionary:
	var fallback:Vector2=desired-Vector2(facing*32.0,14.0)
	if not is_instance_valid(stage) or not is_instance_valid(sprite) or sprite.texture==null:return {"point":fallback,"alpha":-1.0,"clearance":0.0,"verified":false}
	var tex:Texture2D=sprite.texture;var entry:Dictionary=_raster_entry(tex)
	if entry.is_empty():return {"point":fallback,"alpha":-1.0,"clearance":0.0,"verified":false}
	var used:Rect2i=entry.used;var im:Image=entry.image
	var low:=Vector2(INF,INF);var high:=Vector2(-INF,-INF)
	for corner in [Vector2(used.position),Vector2(used.end.x,used.position.y),Vector2(used.position.x,used.end.y),Vector2(used.end)]:
		var q:Vector2=corner-tex.get_size()*.5
		if sprite.flip_h:q.x=-q.x
		if sprite.flip_v:q.y=-q.y
		var p:Vector2=stage.to_local(sprite.to_global(q))
		low=Vector2(minf(low.x,p.x),minf(low.y,p.y));high=Vector2(maxf(high.x,p.x),maxf(high.y,p.y))
	var edge:float=low.x if facing>0 else high.x
	var end:=Vector2(edge-facing*44.0,clampf(desired.y-14.0,low.y,high.y))
	var local:Vector2=sprite.to_local(stage.to_global(end))
	if sprite.flip_h:local.x=-local.x
	if sprite.flip_v:local.y=-local.y
	local+=tex.get_size()*.5
	var pixel:=Vector2i(floori(local.x),floori(local.y))
	var alpha:float=im.get_pixelv(pixel).a if Rect2i(Vector2i.ZERO,im.get_size()).has_point(pixel) else 0.0
	return {"point":end,"alpha":alpha,"clearance":absf(end.x-edge),"verified":alpha<.01}

static func torso_point(stage:Node2D,sprite:Sprite2D,actor:Dictionary,size:int,pose:String,forward:float,fallback:Vector2)->Vector2:
	if not is_instance_valid(sprite) or not is_instance_valid(stage) or sprite.texture==null:return fallback
	var layout:Dictionary=Art.hero_render_layout(actor,size,int(actor.get("avatar",0)),pose) if not bool(actor.get("is_enemy",false)) else {}
	if layout.is_empty() or Vector2(layout.get("canvas_size",Vector2i.ZERO))!=sprite.texture.get_size():return stage.to_local(sprite.to_global(Vector2.ZERO))+Vector2(forward*18.0,0.0)
	var body_h:float=float(layout.get("visible_body_h",size*.78))
	var local:=Vector2(float(layout.get("body_x_canvas",size*.5)),float(layout.get("head_y",size*.2))+body_h*.47)-sprite.texture.get_size()*.5
	if sprite.flip_h:local.x=-local.x
	if sprite.flip_v:local.y=-local.y
	var at:Vector2=stage.to_local(sprite.to_global(local))
	return at+Vector2(forward*body_h*.14*absf(sprite.scale.x),0.0)

# The approved mage outfits have an outstretched free hand in front; the
# staff may be behind the head. Search only the real forward alpha contour
# near the arm height. This is a visible contour, not a fabricated skeletal
# joint; the native proof must verify the release visually on the outfit.
static func casting_hand(stage:Node2D,sprite:Sprite2D,actor:Dictionary,size:int,facing:float,fallback:Vector2)->Dictionary:
	if not is_instance_valid(sprite) or not is_instance_valid(stage) or sprite.texture==null:return {"point":fallback,"alpha":0.0}
	var layout:Dictionary=Art.hero_render_layout(actor,size,int(actor.get("avatar",0)),"idle") if not bool(actor.get("is_enemy",false)) else {}
	if layout.is_empty() or Vector2(layout.get("canvas_size",Vector2i.ZERO))!=sprite.texture.get_size():return silhouette_contact(stage,sprite,fallback,-facing)
	var h:float=float(layout.get("visible_body_h",size*.78))
	var local:=Vector2(float(layout.get("body_x_canvas",size*.5))+h*.32,float(layout.get("head_y",size*.2))+h*.40)-sprite.texture.get_size()*.5
	if sprite.flip_h:local.x=-local.x
	if sprite.flip_v:local.y=-local.y
	return silhouette_contact(stage,sprite,stage.to_local(sprite.to_global(local)),-facing)

static func passive(layer:CanvasItem,cue:Dictionary,at:Vector2,t:float,s:float)->void:
	var alpha:float=(1.0-t)*.62
	match str(cue.get("style","")):
		"cold_focus":stamp(layer,"brush",at-Vector2(0,8)*s,Vector2(29,9)*s,-.5,Color("c8a9ee"),alpha)
		"arcane_pen":stamp(layer,"spark",at+Vector2(1,-8)*s,Vector2(24,7)*s,-.6,Color("94dbf4"),alpha)
		"keen_eye":stamp(layer,"spark",at,Vector2(23,5)*s,0.0,Color("ffe9a8"),alpha)
		"rage_gain":
			for j in clampi(int(cue.get("rage",0)),0,3):stamp(layer,"brush",at+Vector2((j-1)*6,-18)*s,Vector2(10,4)*s,-PI*.5,Color("e88283"),alpha)

# Short tapered irregular pigment ribbon, not a hollow vector arc.
static func _ribbon(layer:CanvasItem,center:Vector2,dir:Vector2,t:float,s:float,palette:Array,alpha:float,broad:bool)->void:
	var n:Vector2=dir.orthogonal()
	var sweep:float=lerpf(-1.2,.72,t)
	var radius:float=(42.0 if broad else 29.0)*s
	var count:int=9 if broad else 6
	for i in count:
		var u:float=float(i)/maxf(1.0,count-1)
		var theta:float=sweep-1.30+u*1.72
		var offset:Vector2=dir*cos(theta)*radius+n*sin(theta)*radius
		var p:Vector2=center+offset
		var tang:float=(dir*(-sin(theta))+n*cos(theta)).angle()
		var taper:float=sin(PI*(u*.86+.10))
		var length:float=(34.0+11.0*taper)*s
		var width:float=(14.0+22.0*taper if broad else 8.0+10.0*taper)*s
		stamp(layer,"smoke",p,Vector2(length*1.23,width*1.55),tang,palette[0],alpha*.67*taper)
		stamp(layer,"brush",p,Vector2(length,width),tang,palette[1],alpha*.95*taper)
		stamp(layer,"brush",p+offset.normalized()*2.2*s,Vector2(length*.86,width*.40),tang,palette[2],alpha*.97*taper)

static func _burst(layer:CanvasItem,at:Vector2,dir:Vector2,t:float,s:float,col:Color,hot:Color,alpha:float,count:int=12,reach:float=42.0)->void:
	# Uneven rays and sparse pigment flecks; deterministic phase variation.
	for i in count:
		var angle:float=dir.angle()+float(i)*2.39996323+.33*sin(float(i)*4.7)
		var d:Vector2=Vector2.from_angle(angle)
		var speed:float=.44+.56*absf(sin(float(i)*7.31+.8))
		var p:Vector2=at+d*(7.0+reach*pow(t,.68)*speed)*s+Vector2(0,9.0*t*t*s)
		var length:float=(11.0+17.0*speed)*(1.0-.48*t)*s
		stamp(layer,"spark",p,Vector2(length,5.5*s),angle,hot if i%3==0 else col,alpha*(.70+.30*speed))
		if i%3==0:stamp(layer,"smoke",p-d*7.0*s,Vector2(14,10)*s,angle,col.darkened(.42),alpha*.37)

# Distinct weapon pigment profiles; afterimages are brush marks from ONE
# actual weapon event, not additional weapons, attacks or phantom targets.
static func _blade_style(layer:CanvasItem,style:String,at:Vector2,dir:Vector2,t:float,s:float,alpha:float,contact:bool)->void:
	var n:Vector2=dir.orthogonal()
	match style:
		"steel_slice":
			_ribbon(layer,at-dir*13*s,dir,t,s*.87,[Color("506976"),Color("a3bec8"),Color("fff0d4")],alpha,false)
			if contact:stamp(layer,"brush",at,Vector2(49,12)*s,dir.angle()-.48,Color("f7eee0"),alpha)
		"guard_cut":
			stamp(layer,"brush",at-dir*5*s,Vector2(57,18)*s,dir.angle()-.36,Color("79cbd2"),alpha*.88)
			stamp(layer,"brush",at,Vector2(40,8)*s,dir.angle()-.36,Color("e3faf0"),alpha)
		"quick_blade":
			for j in 2:stamp(layer,"brush",at-dir*(6+j*13)*s+n*(j*8-4)*s,Vector2(52.0-float(j)*13,9.0-float(j)*2)*s,dir.angle()+.27-float(j)*.34,Color("e4e6ff") if j==0 else Color("8b91c3"),alpha*(1.0-float(j)*.42))
		"hidden_blade":
			stamp(layer,"smoke",at-dir*12*s,Vector2(41,32)*s,dir.angle(),Color("743879"),alpha*.58)
			stamp(layer,"brush",at,Vector2(63,12)*s,dir.angle()-.65,Color("d297ed"),alpha)
			stamp(layer,"spark",at+dir*6*s,Vector2(30,8)*s,dir.angle()-.65,Color("fff0ff"),alpha*.95)
		"shadow_cut":
			for j in 3:stamp(layer,"smoke",at-dir*(12+j*12)*s+n*sin(t*5+float(j)*1.5)*16*s,Vector2(50,30)*s,dir.angle(),Color("534476"),alpha*(.64-float(j)*.13))
			_ribbon(layer,at-dir*10*s,dir,t,s*.85,[Color("51446c"),Color("9178c1"),Color("e0d1ff")],alpha,false)
		"great_swing":
			_ribbon(layer,at-dir*15*s,dir,t,s*.94,[Color("86562f"),Color("e4ad55"),Color("fff2b0")],alpha,true)
			if contact:stamp(layer,"smoke",at+Vector2(0,12)*s,Vector2(55,20)*s,dir.angle(),Color("8c7354"),alpha*.58)
		"blood_rush":
			# Burgundy energy, not graphic blood or fabricated lifesteal.
			_ribbon(layer,at-dir*16*s,dir,t,s*1.04,[Color("702d47"),Color("ca5863"),Color("ffc2a2")],alpha,true)
			stamp(layer,"brush",at-dir*9*s,Vector2(66,16)*s,dir.angle()+.35,Color("ffd6b0"),alpha)

static func windup(layer:CanvasItem,cue:Dictionary,a:Vector2,b:Vector2,t:float,s:float)->void:
	var dir:Vector2=(b-a).normalized() if str(cue.style) in RANGED else Vector2(float(cue.get("visual_facing",1.0)),0)
	if dir.is_zero_approx():return
	var n:Vector2=dir.orthogonal()
	var incoming:float=pow(maxf(0.0,sin(PI*clampf(t*.94+.06,0.0,1.0))),.67)
	match str(cue.style):
		"shield_bash":
			# Compact plate-driven movement, steel dust drawn on the moving
			# front of the actual warrior, not a fake pre-impact shield proc.
			stamp(layer,"smoke",a-dir*10*s,Vector2(62,43)*s,dir.angle(),Color("638b9b"),incoming*.72)
			stamp(layer,"brush",a-dir*7*s,Vector2(71,23)*s,dir.angle(),Color("98c7d6"),incoming*.96)
			stamp(layer,"brush",a,Vector2(40,11)*s,dir.angle(),Color("fff0ce"),incoming)
			for j in 3:
				var q:Vector2=a-dir*(8.0+j*10.0)*s+n*(j-1)*11.0*s
				stamp(layer,"spark",q,Vector2(25,4)*s,dir.angle()+float(j-1)*.15,Color("ffd89d"),incoming*.78)
		"cleave":
			_ribbon(layer,a-dir*13*s,dir,t,s,[Color("773f32"),Color("e48b53"),Color("ffe0a2")],incoming,true)
			for i in 4:
				var p:Vector2=a-dir*(9.0+float(i)*9.0)*s+n*sin(float(i)*2.4+t*PI)*17.0*s
				stamp(layer,"smoke",p,Vector2(24,16)*s,dir.angle(),Color("b47241"),incoming*.35)
		"steel_slice","guard_cut","quick_blade","hidden_blade","shadow_cut","great_swing","blood_rush":
			_blade_style(layer,str(cue.style),a,dir,t,s,incoming,false)
		"arcane_orb":
			var p:Vector2=a.lerp(b,pow(clampf(t,0.0,1.0),.68))+Vector2(0,-9*s*sin(PI*t))
			var k:float=s*lerpf(.18,1.0,smoothstep(.15,.37,t))
			stamp(layer,"smoke",p-dir*16*k,Vector2(57,29)*k,dir.angle(),Color("3b7fa8"),incoming*.65)
			stamp(layer,"flame",p-dir*4*k,Vector2(39,24)*k,dir.angle(),Color("79c9f3"),incoming*.92)
			stamp(layer,"smoke",p,Vector2(23,21)*k,0.0,Color("d8f6ff"),incoming)
			for j in 4:stamp(layer,"spark",p-dir*float(j)*10*k+n*sin(t*9+j*2)*8*k,Vector2(11,4)*k,dir.angle(),Color("d3f0ff"),incoming*.58)
		"arcane_bolt":
			var p:Vector2=a.lerp(b,pow(clampf(t,0.0,1.0),.70))
			var k:float=s*lerpf(.18,1.0,smoothstep(.16,.35,t))
			stamp(layer,"smoke",p-dir*24*k,Vector2(66,21)*k,dir.angle(),Color("388b91"),incoming*.63)
			stamp(layer,"brush",p-dir*10*k,Vector2(53,12)*k,dir.angle(),Color("67e0d3"),incoming)
			stamp(layer,"spark",p,Vector2(24,6)*k,dir.angle(),Color("e7fff0"),incoming)
		"arrow","aim_arrow","volley_arrow":
			# The real existing BowVFX shaft has the same a,b and duration.
			# Pigment tail ONLY, no second shaft or unrecorded target.
			var p:Vector2=a.lerp(b,t)
			var length:float=56.0 if cue.style=="aim_arrow" else (39.0 if cue.style=="volley_arrow" else 30.0)
			stamp(layer,"brush",p-dir*length*.58*s,Vector2(length,5 if cue.style=="arrow" else 8)*s,dir.angle(),cue.color,incoming*.85)
			if cue.style=="aim_arrow":stamp(layer,"spark",p-dir*15*s,Vector2(30,4)*s,dir.angle(),Color("fff3bd"),incoming*.93)
			if cue.style=="volley_arrow":
				for j in 2:stamp(layer,"brush",p-dir*(13+j*11)*s+n*(j*2-1)*6*s,Vector2(24,4)*s,dir.angle(),Color("a9e3ce"),incoming*.60)
		"fire_wave":
			# A single continuous projectile for this exact attack event.
			# Warm pigment plume with luminous inner flame, embers remain
			# visual particles inside this one projectile, not extra strikes.
			var p:Vector2=a.lerp(b,pow(clampf(t,0.0,1.0),.70))+Vector2(0,-9.0*s*sin(PI*t))
			# Tiny at the real forward release and grows only after leaving
			# the caster silhouette; no head-covering plume or screen wash.
			var k:float=s*lerpf(.10,1.0,smoothstep(.20,.44,t))
			for i in range(3,-1,-1):
				var q:Vector2=p-dir*(17.0+float(i)*15.0)*k+n*sin(t*7.0+float(i)*1.6)*8.0*k
				stamp(layer,"smoke",q,Vector2(49.0+float(i)*5.0,29.0+float(i)*5.0)*k,dir.angle(),Color("6e302b"),incoming*(.48-float(i)*.06))
			stamp(layer,"flame",p-dir*20*k,Vector2(100,51)*k,dir.angle(),Color("d93a17"),incoming*.94)
			stamp(layer,"flame",p-dir*12*k+n*5*k,Vector2(86,39)*k,dir.angle()-.14,Color("ff7424"),incoming)
			stamp(layer,"flame",p-dir*4*k,Vector2(66,29)*k,dir.angle(),Color("ffc54d"),incoming)
			stamp(layer,"flame",p+dir*8*k,Vector2(41,16)*k,dir.angle(),Color("fff2b0"),incoming)
			for i in 8:
				var q:Vector2=p-dir*(13+float(i)*9)*k+n*sin(float(i)*2.7+t*8)*24*k
				stamp(layer,"spark",q,Vector2(13,4.5)*k,dir.angle()+.20*sin(float(i)),Color("ffcf74"),incoming*.82)
			for j in 3:
				var angle:float=dir.angle()+float(j-1)*.29+.10*sin(t*7+j)
				var q:Vector2=p-dir*(20+j*8)*k+n*sin(j*2.7+t*5)*20*k
				stamp(layer,"flame",q,Vector2(43.0-float(j)*7,13.0+float(j)*3)*k,angle,Color("ef6b2b") if j%2==0 else Color("ffc36e"),incoming*(.49-float(j)*.09))

static func impact(layer:CanvasItem,cue:Dictionary,a:Vector2,b:Vector2,t:float,s:float)->void:
	var dir:Vector2=Vector2(float(cue.get("visual_facing",1.0)),0)
	if dir.is_zero_approx():dir=Vector2.RIGHT
	var fade:float=pow(maxf(0.0,1.0-t),.82)
	if str(cue.kind)=="miss":
		# A whiff moves away from contact; no damaging target flash.
		stamp(layer,"brush",b+dir.orthogonal()*(17.0+24.0*t)*s,Vector2(36,12)*s,dir.angle(),Color("c3d7dd"),fade*.48);return
	if not bool(cue.get("contact",false)):return
	if int(cue.get("damage",0))<=0:
		# Actual full absorb only. No red/hurt/synthetic HP damage.
		if int(cue.get("absorbed",0))>0:
			stamp(layer,"smoke",b,Vector2(64,88)*s,dir.angle(),Color("7bc0d8"),fade*.74)
			stamp(layer,"brush",b-dir*6*s,Vector2(50,14)*s,dir.angle()+PI*.42,Color("d3f0ef"),fade*.82)
			_burst(layer,b,dir,t,s,Color("8dcfe6"),Color("e0f9f4"),fade*.7,8,35.0)
		return
	match str(cue.style):
		"shield_bash":
			stamp(layer,"smoke",b-dir*3*s,Vector2(86,69)*s,dir.angle(),Color("426f83"),fade*.88)
			stamp(layer,"brush",b-dir*4*s,Vector2(82,34)*s,dir.angle(),Color("91cbd8"),fade)
			stamp(layer,"brush",b,Vector2(55,21)*s,dir.angle(),Color("e5f4ed"),fade)
			stamp(layer,"spark",b,Vector2(50,29)*s,dir.angle(),Color("fff2cd"),fade)
			for j in 3:stamp(layer,"spark",b+dir*10*s,Vector2(55,6)*s,dir.angle()+float(j-1)*.54,Color("ffdf9a"),fade*.92)
			_burst(layer,b,dir,t,s,Color("9fc8d0"),Color("ffdf98"),fade,16,56.0)
		"fire_wave":
			stamp(layer,"smoke",b,Vector2(85,71)*s*(.68+t*.61),dir.angle(),Color("923523"),fade*.82)
			stamp(layer,"flame",b-dir*6*s,Vector2(80,60)*s,dir.angle(),Color("e84b19"),fade)
			# Localized contact burst, forked flame tongues curl away from
			# the actual hit, with a bright core rather than a full-screen flash.
			for j in 3:
				var angle:float=dir.angle()+float(j-1)*.61
				stamp(layer,"flame",b+Vector2.from_angle(angle)*(10.0+18.0*t)*s,Vector2(65,32)*s,angle,Color("ff9b36"),fade*.94)
			stamp(layer,"flame",b+dir*4*s,Vector2(49,29)*s,dir.angle(),Color("fff0ac"),fade)
			_burst(layer,b,dir,t,s,Color("ff8c35"),Color("ffe99e"),fade,14,49.0)
		"steel_slice","guard_cut","quick_blade","hidden_blade","shadow_cut","great_swing","blood_rush":
			_blade_style(layer,str(cue.style),b,dir,t,s,fade,true)
			var count:int=7 if cue.style in ["quick_blade","hidden_blade","guard_cut"] else 11
			_burst(layer,b,dir,t,s,cue.color,cue.color.lightened(.54),fade,count,39.0 if count==7 else 49.0)
		"arcane_orb":
			stamp(layer,"smoke",b,Vector2(59,50)*s,dir.angle(),Color("589fc8"),fade*.79)
			stamp(layer,"flame",b-dir*4*s,Vector2(45,28)*s,dir.angle(),Color("9ed8fa"),fade)
			stamp(layer,"smoke",b,Vector2(27,24)*s,0.0,Color("edfaff"),fade)
			_burst(layer,b,dir,t,s,Color("72b7e5"),Color("ecf9ff"),fade,10,37.0)
		"arcane_bolt":
			stamp(layer,"smoke",b,Vector2(39,46)*s,dir.angle(),Color("459b9b"),fade*.74)
			stamp(layer,"brush",b,Vector2(42,13)*s,dir.angle(),Color("b9fff0"),fade)
			_burst(layer,b,dir,t,s,Color("68d5c9"),Color("e2fff0"),fade,8,31.0)
		"arrow","aim_arrow","volley_arrow":
			var w:float=34.0 if cue.style=="aim_arrow" else 24.0
			stamp(layer,"spark",b,Vector2(w,10)*s,dir.angle(),cue.color.lightened(.48),fade)
			_burst(layer,b,dir,t,s,cue.color,cue.color.lightened(.60),fade,9 if cue.style=="aim_arrow" else 6,36.0)
		"cleave":
			# Contact pigment continues the actual weapon's sweep, rather
			# than inventing a second blade or drawing a target circle.
			_ribbon(layer,b-dir*16*s,dir,t,s,[Color("8c3928"),Color("f18a43"),Color("ffe2a5")],fade,true)
			stamp(layer,"brush",b,Vector2(69,18)*s,dir.angle()+.54,Color("fff1c8"),fade)
			stamp(layer,"smoke",b+Vector2(0,12)*s,Vector2(58,21)*s,dir.angle(),Color("80604a"),fade*.61)
			_burst(layer,b,dir,t,s,Color("e29b51"),Color("ffeeae"),fade,17,58.0)
	if int(cue.get("absorbed",0))>0:stamp(layer,"smoke",b,Vector2(53,66)*s,dir.angle(),Color("86d3ec"),fade*.45)
	if bool(cue.get("crit",false)):_burst(layer,b,dir,t,s,Color("d9ac67"),Color("fff0bd"),fade*.82,5,45.0)


static func status(layer:CanvasItem,cue:Dictionary,at:Vector2,t:float,s:float)->void:
	var style:String=str(cue.style);var fade:float=1.0-t;var col:Color=cue.color
	if str(cue.kind) in ["dot","reflect"] and int(cue.get("damage",0))<=0:
		if int(cue.get("absorbed",0))>0:
			stamp(layer,"smoke",at,Vector2(42,56)*s,0.0,Color("86d3ec"),fade*.56)
			_burst(layer,at,Vector2.UP,t,s,Color("8dcfe6"),Color("e0f9f4"),fade*.62,5,28.0)
		return
	match style:
		"guard_on","shield_on","phase_shield":
			for j in 5:
				var angle:float=-1.05+float(j)*.48
				stamp(layer,"brush",at+Vector2.from_angle(angle)*30*s,Vector2(28,9)*s,angle+PI*.5,col,fade*.77)
			stamp(layer,"smoke",at,Vector2(58,74)*s,0.0,col,fade*.34)
		"guard_off","shield_off","shadow_off","rage_off","fade":
			for j in 4:stamp(layer,"smoke",at+Vector2((j-1.5)*12,-t*(16+j*4))*s,Vector2(23,22)*s,float(j)*.45,col,fade*.60)
		"shadow_on","wither":
			for j in 4:stamp(layer,"smoke",at+Vector2(sin(j*2.4+t*3)*22,-10+j*7)*s,Vector2(35,25)*s,j*.5,col,fade*.57)
		"rage_on":
			stamp(layer,"smoke",at,Vector2(62,53)*s,0.0,Color("b75862"),fade*.70)
			_burst(layer,at,Vector2.UP,t,s,col,Color("ffc3a0"),fade*.68,7,30.0)
		"mark":
			for j in 4:
				var d:Vector2=Vector2.from_angle(float(j)*PI*.5)
				stamp(layer,"spark",at+d*23*s,Vector2(17,5)*s,d.angle()+PI*.5,col,fade*.86)
		"stun":
			for j in 3:
				var pos:Vector2=at+Vector2.from_angle(t*TAU+float(j)*TAU/3)*Vector2(20,8)*s-Vector2(0,23*s)
				stamp(layer,"spark",pos,Vector2(14,7)*s,t*4+j,col.lightened(.45),fade)
		"bleed","burn","dot":
			for j in 5:
				var pos:Vector2=at+Vector2(float(j-2)*9,(26*t if style=="bleed" else -24*t)+sin(j*3.1+t*TAU)*7)*s
				stamp(layer,"flame" if style=="burn" else "brush",pos,Vector2(16,12)*s,-PI*.5 if style!="bleed" else PI*.5,col,fade*.76)
		"heal":
			for j in 4:stamp(layer,"spark",at+Vector2((j-1.5)*13,-t*29)*s,Vector2(17,7)*s,-PI*.5,col.lightened(.30),fade*.88)
		"reflect":_burst(layer,at,Vector2.UP,t,s,col,col.lightened(.55),fade*.84,8,37.0)
		"forfeit":stamp(layer,"smoke",at+Vector2(0,-t*12*s),Vector2(41,30)*s,0.0,col,fade*.44)
		"status":stamp(layer,"smoke",at,Vector2(40,42)*s,0.0,col,fade*.42)
	if int(cue.get("absorbed",0))>0:stamp(layer,"smoke",at,Vector2(43,54)*s,0.0,Color("86d3ec"),fade*.42)
