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
static var _contact_images:Dictionary={}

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
static func silhouette_contact(stage:Node2D,sprite:Sprite2D,desired:Vector2,facing:float)->Dictionary:
	if not is_instance_valid(stage) or not is_instance_valid(sprite) or sprite.texture==null:return {"point":desired,"alpha":0.0}
	var tex:Texture2D=sprite.texture
	var key:int=tex.get_instance_id()
	var entry:Dictionary
	if _contact_images.has(key):entry=_contact_images[key]
	else:
		var raster:Image=tex.get_image()
		if raster==null or raster.is_empty():return {"point":desired,"alpha":0.0}
		if raster.is_compressed():raster.decompress()
		var bounds:Rect2i=raster.get_used_rect()
		if not bounds.has_area():return {"point":desired,"alpha":0.0}
		entry={"image":raster,"used":bounds}
		if _contact_images.size()>=8:_contact_images.erase(_contact_images.keys()[0])
		_contact_images[key]=entry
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

static func windup(layer:CanvasItem,cue:Dictionary,a:Vector2,b:Vector2,t:float,s:float)->void:
	var dir:Vector2=(b-a).normalized() if str(cue.style)=="fire_wave" else Vector2(float(cue.get("visual_facing",1.0)),0)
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
		"fire_wave":
			# A single continuous projectile for this exact attack event.
			# Warm pigment plume with luminous inner flame, embers remain
			# visual particles inside this one projectile, not extra strikes.
			var p:Vector2=a.lerp(b,clampf(t,0.0,1.0))+Vector2(0,-11.0*s*sin(PI*t))
			for i in range(3,-1,-1):
				var q:Vector2=p-dir*(17.0+float(i)*15.0)*s+n*sin(t*7.0+float(i)*1.6)*8.0*s
				stamp(layer,"smoke",q,Vector2(56.0+float(i)*5.0,38.0+float(i)*5.0)*s,dir.angle(),Color("6e302b"),incoming*(.48-float(i)*.06))
			# Red orange outer tongues, golden orange mantle, hot opaque
			# cream core. Distinct smooth silhouette, not overlapping grid.
			stamp(layer,"flame",p-dir*23*s,Vector2(133,76)*s,dir.angle(),Color("d93a17"),incoming*.97)
			stamp(layer,"flame",p-dir*15*s+n*5*s,Vector2(112,60)*s,dir.angle()-.14,Color("ff7424"),incoming)
			stamp(layer,"flame",p-dir*4*s,Vector2(91,44)*s,dir.angle(),Color("ffc54d"),incoming)
			stamp(layer,"flame",p+dir*9*s,Vector2(59,25)*s,dir.angle(),Color("fff2b0"),incoming)
			for i in 10:
				var q:Vector2=p-dir*(15+float(i)*9)*s+n*sin(float(i)*2.7+t*8)*28*s
				stamp(layer,"spark",q,Vector2(15,5.5)*s,dir.angle()+.20*sin(float(i)),Color("ffcf74"),incoming*.88)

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
			stamp(layer,"smoke",b,Vector2(105,92)*s*(.68+t*.61),dir.angle(),Color("923523"),fade*.82)
			stamp(layer,"flame",b-dir*6*s,Vector2(100,77)*s,dir.angle(),Color("e84b19"),fade)
			# Localized contact burst, forked flame tongues curl away from
			# the actual hit, with a bright core rather than a full-screen flash.
			for j in 3:
				var angle:float=dir.angle()+float(j-1)*.61
				stamp(layer,"flame",b+Vector2.from_angle(angle)*(10.0+18.0*t)*s,Vector2(82,39)*s,angle,Color("ff9b36"),fade*.94)
			stamp(layer,"flame",b+dir*4*s,Vector2(61,37)*s,dir.angle(),Color("fff0ac"),fade)
			_burst(layer,b,dir,t,s,Color("ff8c35"),Color("ffe99e"),fade,18,61.0)
		"cleave":
			# Contact pigment continues the actual weapon's sweep, rather
			# than inventing a second blade or drawing a target circle.
			_ribbon(layer,b-dir*16*s,dir,t,s,[Color("8c3928"),Color("f18a43"),Color("ffe2a5")],fade,true)
			stamp(layer,"brush",b,Vector2(69,18)*s,dir.angle()+.54,Color("fff1c8"),fade)
			stamp(layer,"smoke",b+Vector2(0,12)*s,Vector2(58,21)*s,dir.angle(),Color("80604a"),fade*.61)
			_burst(layer,b,dir,t,s,Color("e29b51"),Color("ffeeae"),fade,17,58.0)
	if int(cue.get("absorbed",0))>0:stamp(layer,"smoke",b,Vector2(53,66)*s,dir.angle(),Color("86d3ec"),fade*.45)
	if bool(cue.get("crit",false)):_burst(layer,b,dir,t,s,Color("d9ac67"),Color("fff0bd"),fade*.82,5,45.0)
