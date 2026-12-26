extends RefCounted
## Original, deterministic brush-stamped presentation prototype. Uses only
## actual sprite transforms and existing weapon masks; never Game, Combat,
## RNG, future events, target prediction, damage or status computation.
## Three styles are intentionally opt-in on the solo replay only. All other
## styles and team/manual rendering stay on the already verified path.
const Art=preload("res://scripts/art.gd")
const STYLES=["shield_bash","fire_wave","cleave"]
const TEX_SIZE=96
static var _stamps:Dictionary={}
static var _anchors:Dictionary={}

static func enabled(cue:Dictionary)->bool:
	return bool(cue.get("painterly",false)) and str(cue.get("style","")) in STYLES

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
			var grain:float=.50+.24*sin(x*38.0+y*21.0)+.16*sin(x*77.0-y*17.0)*cos(y*53.0+x*13.0)
			var warp:float=.12*sin(angle*7.0+.45)+.07*sin(angle*13.0-.85)+.05*sin(x*19.0+y*11.0)
			var d:float=Vector2(x,y).length()+warp
			var alpha:float=0.0
			var pigment:float=1.0
			match kind:
				"brush":
					# An elongated, uneven pigment ridge with fine bristle breaks.
					var taper:float=maxf(.12,.78-.38*x)
					d=Vector2(x,y/taper).length()+.10*sin(x*37.0+y*17.0)+.07*sin(y*89.0)
					alpha=(1.0-smoothstep(.22,.96,d))*(.55+.45*grain)
					pigment=.70+.30*grain
				"flame":
					# Blown flame: coherent hot center, feathered asymmetric tongues.
					var bend:float=y+.16*sin(x*5.2)+.08*sin(x*13.0)
					var taper:float=maxf(.18,.83-.28*x+.10*sin(x*9.0))
					d=Vector2(x,bend/taper).length()+.12*sin(angle*8.0+x*8.0)+.08*sin(x*27.0-y*24.0)
					alpha=(1.0-smoothstep(.15,.98,d))*(.52+.48*grain)
					pigment=.70+.30*grain
				"spark":
					d=Vector2(x,y*2.7).length()+.05*sin(x*18.0)
					alpha=pow(maxf(0.0,1.0-smoothstep(.02,.98,d)),1.6)
					pigment=.92+.08*grain
				_: # smoke/impact dust, diffuse irregular edge, no outline
					alpha=pow(maxf(0.0,1.0-smoothstep(.02,1.02,d)),1.4)*(.55+.45*grain)
					pigment=.60+.40*grain
			# Fully transparent border keeps rotated/linear-filtered stamps soft.
			alpha*=1.0-smoothstep(.84,1.0,maxf(absf(x),absf(y)))
			image.set_pixel(ix,iy,Color(pigment,pigment,pigment,clampf(alpha,0.0,1.0)))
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
static func weapon_point(stage:Node2D,sprite:Sprite2D,actor:Dictionary,size:int,pose:String,mode:String,fallback:Vector2)->Vector2:
	if not is_instance_valid(stage) or not is_instance_valid(sprite) or sprite.texture==null:return fallback
	var mask:Texture2D=Art.weapon_mask(actor,size,int(actor.get("avatar",0)),pose)
	if mask==null or mask.get_size()!=sprite.texture.get_size():return fallback
	var key:String="%d:%s"%[mask.get_instance_id(),mode]
	var measured:Vector2
	if _anchors.has(key):measured=_anchors[key]
	else:
		var im:Image=mask.get_image()
		if im==null or im.is_empty():return fallback
		if im.is_compressed():im.decompress()
		var used:Rect2i=im.get_used_rect()
		if not used.has_area():return fallback
		var total:float=0.0;var accum:=Vector2.ZERO
		# Staff tip = top strip of real emission mask; sword tip = forward
		# strip. The alpha-weighted point is on the blade/staff, not its bbox
		# empty corner. Respect the existing Sprite2D mirror afterwards.
		var top:int=used.position.y
		var bottom:int=mini(used.end.y,used.position.y+maxi(2,roundi(used.size.y*.18))) if mode=="staff" else used.end.y
		var left:int=used.position.x if mode=="staff" else maxi(used.position.x,used.end.x-maxi(2,roundi(used.size.x*.17)))
		for y in range(top,bottom):
			for x in range(left,used.end.x):
				var alpha:float=im.get_pixel(x,y).a
				if alpha>.16:accum+=Vector2(x,y)*alpha;total+=alpha
		if total<=.001:return fallback
		measured=accum/total-mask.get_size()*.5
		if _anchors.size()>=96:_anchors.erase(_anchors.keys()[0])
		_anchors[key]=measured
	if sprite.flip_h:measured.x=-measured.x
	if sprite.flip_v:measured.y=-measured.y
	return stage.to_local(sprite.to_global(measured))

static func torso_point(stage:Node2D,sprite:Sprite2D,actor:Dictionary,size:int,pose:String,forward:float,fallback:Vector2)->Vector2:
	if not is_instance_valid(sprite) or not is_instance_valid(stage) or sprite.texture==null:return fallback
	var layout:Dictionary=Art.hero_render_layout(actor,size,int(actor.get("avatar",0)),pose)
	if layout.is_empty() or Vector2(layout.get("canvas_size",Vector2i.ZERO))!=sprite.texture.get_size():return stage.to_local(sprite.to_global(Vector2.ZERO))+Vector2(forward*18.0,0.0)
	var body_h:float=float(layout.get("visible_body_h",size*.78))
	var local:=Vector2(float(layout.get("body_x_canvas",size*.5)),float(layout.get("head_y",size*.2))+body_h*.47)-sprite.texture.get_size()*.5
	if sprite.flip_h:local.x=-local.x
	if sprite.flip_v:local.y=-local.y
	var at:Vector2=stage.to_local(sprite.to_global(local))
	return at+Vector2(forward*body_h*.14*absf(sprite.scale.x),0.0)

# Short tapered irregular pigment ribbon, not a hollow vector arc.
static func _ribbon(layer:CanvasItem,center:Vector2,dir:Vector2,t:float,s:float,palette:Array,alpha:float,broad:bool)->void:
	var n:Vector2=dir.orthogonal()
	var sweep:float=lerpf(-1.2,.72,t)
	var radius:float=(39.0 if broad else 28.0)*s
	var count:int=9 if broad else 6
	for i in count:
		var u:float=float(i)/maxf(1.0,count-1)
		var theta:float=sweep-1.30+u*1.72
		var offset:Vector2=dir*cos(theta)*radius+n*sin(theta)*radius
		var p:Vector2=center+offset
		var tang:float=(dir*(-sin(theta))+n*cos(theta)).angle()
		var taper:float=sin(PI*(u*.86+.10))
		var length:float=(28.0+10.0*taper)*s
		var width:float=(10.0+20.0*taper if broad else 6.0+9.0*taper)*s
		stamp(layer,"smoke",p,Vector2(length*1.25,width*1.60),tang,palette[0],alpha*.55*taper)
		stamp(layer,"brush",p,Vector2(length,width),tang,palette[1],alpha*.95*taper)
		stamp(layer,"brush",p+offset.normalized()*2.2*s,Vector2(length*.78,width*.34),tang,palette[2],alpha*.88*taper)

static func _burst(layer:CanvasItem,at:Vector2,dir:Vector2,t:float,s:float,col:Color,hot:Color,alpha:float,count:int=12,reach:float=42.0)->void:
	# Uneven rays and sparse pigment flecks; deterministic phase variation.
	for i in count:
		var angle:float=dir.angle()+float(i)*2.39996323+.33*sin(float(i)*4.7)
		var d:Vector2=Vector2.from_angle(angle)
		var speed:float=.44+.56*absf(sin(float(i)*7.31+.8))
		var p:Vector2=at+d*(7.0+reach*pow(t,.68)*speed)*s+Vector2(0,9.0*t*t*s)
		var length:float=(8.0+13.0*speed)*(1.0-.52*t)*s
		stamp(layer,"spark",p,Vector2(length,4.0*s),angle,hot if i%3==0 else col,alpha*(.54+.43*speed))
		if i%3==0:stamp(layer,"smoke",p-d*7.0*s,Vector2(14,10)*s,angle,col.darkened(.42),alpha*.37)

static func windup(layer:CanvasItem,cue:Dictionary,a:Vector2,b:Vector2,t:float,s:float)->void:
	var dir:Vector2=(b-a).normalized() if str(cue.style)=="fire_wave" else Vector2(float(cue.get("visual_facing",1.0)),0)
	if dir.is_zero_approx():return
	var n:Vector2=dir.orthogonal()
	var incoming:float=sin(PI*clampf(t*.94+.06,0.0,1.0))
	match str(cue.style):
		"shield_bash":
			# Compact plate-driven movement, steel dust drawn on the moving
			# front of the actual warrior, not a fake pre-impact shield proc.
			stamp(layer,"smoke",a-dir*10*s,Vector2(48,33)*s,dir.angle(),Color("5b8997"),incoming*.65)
			stamp(layer,"brush",a-dir*5*s,Vector2(56,17)*s,dir.angle(),Color("a5d6dd"),incoming*.82)
			stamp(layer,"brush",a,Vector2(25,6)*s,dir.angle(),Color("f5efcf"),incoming*.85)
		"cleave":
			_ribbon(layer,a-dir*13*s,dir,t,s,[Color("773f32"),Color("e48b53"),Color("ffe0a2")],incoming,true)
			for i in 4:
				var p:Vector2=a-dir*(9.0+float(i)*9.0)*s+n*sin(float(i)*2.4+t*PI)*17.0*s
				stamp(layer,"smoke",p,Vector2(24,16)*s,dir.angle(),Color("b47241"),incoming*.35)
		"fire_wave":
			# A single continuous projectile for this exact attack event.
			# Warm pigment plume with luminous inner flame, embers remain
			# visual particles inside this one projectile, not extra strikes.
			var p:Vector2=a.lerp(b,clampf(t,0.0,1.0))+Vector2(0,-11.0*s*sin(PI*t))
			for i in range(4,-1,-1):
				var q:Vector2=p-dir*(11.0+float(i)*13.0)*s+n*sin(t*9.0+float(i)*1.8)*7.0*s
				stamp(layer,"smoke",q,Vector2(47.0+float(i)*4.0,32.0+float(i)*6.0)*s,dir.angle(),Color("7d3028"),incoming*(.52-float(i)*.055))
			stamp(layer,"flame",p-dir*20*s,Vector2(98,66)*s,dir.angle(),Color("f2572b"),incoming*.98)
			stamp(layer,"flame",p-dir*5*s,Vector2(68,44)*s,dir.angle(),Color("ffab46"),incoming)
			stamp(layer,"flame",p+dir*6*s,Vector2(37,23)*s,dir.angle(),Color("fff0ad"),incoming*.96)
			for i in 7:
				var q:Vector2=p-dir*(10+float(i)*8)*s+n*sin(float(i)*2.9+t*8)*24*s
				stamp(layer,"spark",q,Vector2(11,5)*s,dir.angle(),Color("ffc768"),incoming*.73)

static func impact(layer:CanvasItem,cue:Dictionary,a:Vector2,b:Vector2,t:float,s:float)->void:
	var dir:Vector2=Vector2(float(cue.get("visual_facing",1.0)),0)
	if dir.is_zero_approx():dir=Vector2.RIGHT
	var fade:float=pow(maxf(0.0,1.0-t),1.25)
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
			stamp(layer,"smoke",b-dir*3*s,Vector2(69,59)*s,dir.angle(),Color("547e8b"),fade*.78)
			stamp(layer,"brush",b,Vector2(62,23)*s,dir.angle(),Color("aad9dd"),fade*.90)
			stamp(layer,"spark",b,Vector2(34,24)*s,dir.angle(),Color("fff1cf"),fade)
			_burst(layer,b,dir,t,s,Color("87b5c3"),Color("ffdd98"),fade,13,51.0)
		"fire_wave":
			stamp(layer,"smoke",b,Vector2(88,80)*s*(.65+t*.68),dir.angle(),Color("94382b"),fade*.76)
			stamp(layer,"flame",b-dir*6*s,Vector2(76,63)*s*(.85+t*.40),dir.angle(),Color("f3692a"),fade*.92)
			stamp(layer,"flame",b+dir*4*s,Vector2(49,39)*s,dir.angle(),Color("ffe29a"),fade)
			_burst(layer,b,dir,t,s,Color("f98442"),Color("ffe599"),fade,16,57.0)
		"cleave":
			# Contact pigment continues the actual weapon's sweep, rather
			# than inventing a second blade or drawing a target circle.
			_ribbon(layer,b-dir*16*s,dir,t,s,[Color("80372d"),Color("e7703d"),Color("ffe2a5")],fade*.92,true)
			stamp(layer,"brush",b,Vector2(52,13)*s,dir.angle()+.54,Color("fff1c8"),fade*.90)
			_burst(layer,b,dir,t,s,Color("d68b49"),Color("ffeeae"),fade,14,53.0)
	if int(cue.get("absorbed",0))>0:stamp(layer,"smoke",b,Vector2(53,66)*s,dir.angle(),Color("86d3ec"),fade*.45)
	if bool(cue.get("crit",false)):_burst(layer,b,dir,t,s,Color("d9ac67"),Color("fff0bd"),fade*.82,5,45.0)
