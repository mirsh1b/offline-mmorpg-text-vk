extends RefCounted
## Original continuous, tapered motion ribbons and localized charge shapes.
## Application is cosmetic only; every origin comes from one entered event
## and the caller's measured sprite geometry. No target/HP/RNG/clock access.
const Brush=preload("res://scripts/team_ability_brushes.gd")
const ARC_STYLES={
	"steel_slice":[44.0,12.0,-1.37,.68,"587b99","d4e5e9"],
	"guard_cut":[32.0,8.0,-.84,.85,"348c96","bcf8ef"],
	"quick_blade":[29.0,6.0,-.95,.36,"606bb7","e9eaff"],
	"hidden_blade":[39.0,9.0,-1.30,.26,"8a46ac","f5d9ff"],
	"shadow_cut":[42.0,13.0,-1.62,.50,"52437f","d5c7f7"],
	"great_swing":[51.0,15.0,-1.56,1.08,"b16c37","fff0ac"],
	"cleave":[57.0,19.0,-1.48,1.23,"b35235","ffd39b"],
	"blood_rush":[49.0,17.0,-1.76,.94,"9c2948","ffb69e"]
}
# Screen-plane energy painted along one curved path. Taper and chromatic
# edge come from continuous geometry, rather than a stack of visible blobs.
static func _ribbon(canvas:CanvasItem,at:Vector2,facing:float,radius:float,width:float,start:float,span:float,alpha:float,outer:Color,hot:Color)->void:
	if alpha<.01 or absf(span)<.02:return
	# Three contiguous, vertex-coloured bands with a tapered feather on
	# both edges. Each is one closed curved polygon, not many stamp calls.
	const STEPS=18
	var ratios:=PackedFloat32Array([-.12,.36,.78,1.0])
	for j in 3:
		var col_a:Color=Color(outer,0.0 if j==0 else alpha*(.52 if j==1 else .94))
		var col_b:Color=Color(outer.lerp(hot,.43),alpha*.52) if j==0 else (Color(hot,alpha*.94) if j==1 else Color(hot,0))
		var points:=PackedVector2Array()
		var colors:=PackedColorArray()
		for edge in 2:
			for i in range(STEPS+1):
				var u:float=float(i if edge==0 else STEPS-i)/STEPS
				var theta:float=start+span*u
				var taper:float=pow(maxf(.01,sin(PI*u)),.63)
				var d:=Vector2(cos(theta)*facing,sin(theta))
				var r:float=radius*(.86+.14*u)
				points.append(at+d*(r+width*taper*ratios[j+edge]))
				colors.append(col_a if edge==0 else col_b)
		canvas.draw_polygon(points,colors)

static func sweep(canvas:CanvasItem,style:String,source:Vector2,facing:float,t:float,s:float,secondary:Variant=null)->bool:
	if not ARC_STYLES.has(style):return false
	var def:Array=ARC_STYLES[style]
	var fade:float=pow(maxf(0.0,sin(PI*clampf(t*.94+.06,0,1))),.74)
	var lead:float=lerpf(float(def[2]),float(def[3]),smoothstep(0,1,t))
	var length:float=lerpf(.18,1.38,smoothstep(.02,.58,t))*(1.0-.44*smoothstep(.66,1,t))
	var forward:Vector2=Vector2(facing,0)
	# The crescent is centred slightly behind its actual opaque blade tip.
	# Its luminous leading edge ends on that tip's current motion plane.
	var r:float=float(def[0])*s
	var anchor:Vector2=source-forward*r*.72
	Brush.stamp(canvas,"smoke",source-forward*9*s,Vector2(49,25)*s,0,Color(def[4]),fade*.24)
	_ribbon(canvas,anchor,facing,r,float(def[1])*s,lead-length,length,fade,Color(def[4]),Color(def[5]))
	# Assassin art has two equipped daggers. A secondary wake is allowed
	# only from a separately measured opaque rear blade of the same sprite.
	if secondary is Vector2 and style in ["quick_blade","hidden_blade","shadow_cut"]:
		var other:Vector2=secondary
		var k:float=.80 if style=="quick_blade" else .62
		_ribbon(canvas,other+forward*r*.40,-facing,r*.68,float(def[1])*s*.68,-lead-length*.75,length*.75,fade*k,Color(def[4]),Color(def[5]))
	return true

static func charge(canvas:CanvasItem,style:String,source:Vector2,facing:float,t:float,s:float,secondary:Variant=null)->void:
	if t<.0:return
	var x:float=clampf(t,0.0,1.0)
	var a:float=smoothstep(.0,.54,x)*(.70+.30*sin(PI*x))*.68
	var face:=Vector2(facing,0)
	# This is source-local preparation, never a target impact/crit or
	# offensive projectile. Shapes use no future damage or passive flags.
	if ARC_STYLES.has(style):
		var def:Array=ARC_STYLES[style]
		var col:=Color(def[5])
		var span:float=1.02 if style in ["great_swing","cleave","blood_rush"] else .65
		_ribbon(canvas,source-face*10*s,facing,12.0*s,3.8*s,-1.2+x*.4,span,a,Color(def[4]),col)
		if secondary is Vector2:Brush.stamp(canvas,"spark",secondary,Vector2(15,3)*s,-.5*facing,col,a)
	elif style=="shield_bash":
		var col:=Color("c4e7e8")
		for i in 3:
			var u:float=float(i)/2
			Brush.stamp(canvas,"brush",source-face*(6.0+5*u)*s+Vector2(0,(u-.5)*17)*s,Vector2((16+6*u)*s,3*s),-.2*facing,col,a*(1-.2*u))
	elif style in ["arcane_orb","arcane_bolt","fire_wave"]:
		var hue:Color=Color("78e8de") if style=="arcane_bolt" else (Color("ffd083") if style=="fire_wave" else Color("94d8fc"))
		Brush.stamp(canvas,"smoke",source,Vector2(30,26)*s*x,0,hue,a*.52)
		for i in 5:
			var angle:float=float(i)*TAU/5.0+x*1.9
			var dot:Vector2=source+Vector2.from_angle(angle)*(4.5+8.0*(1-x))*s
			Brush.stamp(canvas,"spark",dot,Vector2(10,3)*s,angle+.8,hue,a)
		Brush.stamp(canvas,"spark",source,Vector2(9,8)*s,0,Color("ffffdc"),a)
	elif style in ["arrow","aim_arrow","volley_arrow"]:
		# Subtle glint on the actual drawn bow/arrow mask, not a second
		# shaft. Aimed release accumulates a precise stronger reflection.
		var hue:=Color("fff0b1") if style=="aim_arrow" else Color("cfded4")
		Brush.stamp(canvas,"spark",source,Vector2(23 if style=="aim_arrow" else 14,3)*s,0,hue,a*.9)

# Release continues into a local curved cut at the one verified inked
# contact. No extra body contact or fabricated second hit. Block and miss
# remain the earlier verified visual paths, with no red damage accent.
static func contact(canvas:CanvasItem,cue:Dictionary,point:Vector2,direction:Vector2,t:float,s:float)->bool:
	var style:String=str(cue.get("style",""))
	if not ARC_STYLES.has(style) or not bool(cue.get("contact",false)) or int(cue.get("damage",0))<=0:return false
	var def:Array=ARC_STYLES[style]
	var face:float=signf(direction.x)
	if face==0.0:face=1.0
	var outer:=Color(def[4]);var hot:=Color(def[5])
	var fade:float=pow(maxf(0.0,1.0-t),1.2)
	var radius:float=(float(def[0])*.65+6*t)*s
	var anchor:Vector2=point-Vector2(face*radius*.85,0)
	_ribbon(canvas,anchor,face,radius,float(def[1])*.82*s,-.65+t*.70,1.12-.32*t,fade,outer,hot)
	Brush.stamp(canvas,"spark",point,Vector2(38,7)*s,-.45*face,hot,fade*.9)
	# Sparks move away from the single real contact, not into other actors.
	var count:int=4 if style in ["quick_blade","hidden_blade","guard_cut"] else 7
	for i in count:
		var theta:float=direction.angle()-.94+float(i)*1.88/maxf(1.0,count-1)
		var d:=Vector2.from_angle(theta)
		var drift:float=(8.0+27.0*t)*(1.0-.12*float(i%3))*s
		Brush.stamp(canvas,"spark",point+d*drift+Vector2(0,8*t*t*s),Vector2(14.0*(1.0-.37*t),2.1)*s,theta,hot if i%2==0 else outer,fade*.82)
	if int(cue.get("absorbed",0))>0:Brush.stamp(canvas,"spark",point,Vector2(26,9)*s,.8*face,Color("afeaf6"),fade*.57)
	if bool(cue.get("crit",false)):Brush.stamp(canvas,"spark",point,Vector2(46,8)*s,.5*face,Color("ffe7a2"),fade*.92)
	return true
