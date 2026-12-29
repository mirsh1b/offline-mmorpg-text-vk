extends RefCounted
## One Mage projectile at the exact registered source/flight/contact. No
## separate particles with hitboxes, no extra strike, no new RNG or time.
## Painterly reusable pigment plus a small coherent luminous nucleus.
const Brush=preload("res://scripts/team_ability_brushes.gd")
const INDIGO=Color("214e83")
const CYAN=Color("66c4ed")
const ICE=Color("aee9ff")
const WHITE=Color("f1fcff")

static func center(a:Vector2,b:Vector2,t:float,s:float)->Vector2:
	return a.lerp(b,pow(clampf(t,0.0,1.0),.68))+Vector2(0,-9*s*sin(PI*t))

static func _nucleus(canvas:CanvasItem,p:Vector2,dir:Vector2,t:float,s:float,alpha:float)->void:
	if alpha<=.005 or s<=.01:return
	Brush.stamp(canvas,"smoke",p,Vector2(43,38)*s,0,INDIGO,alpha*.67)
	Brush.stamp(canvas,"smoke",p,Vector2(30,28)*s,0,CYAN,alpha*.84)
	# One dense and warm-white inner point anchors the glow instead of a
	# translucent shapeless cloud. Restrained curved wisps hug its rim.
	Brush.stamp(canvas,"smoke",p,Vector2(19,18)*s,0,ICE,alpha)
	canvas.draw_circle(p,6.0*s,Color(ICE,alpha*.94),true,-1.0,true)
	canvas.draw_circle(p+dir*1.9*s,3.8*s,Color(WHITE,alpha),true,-1.0,true)
	var turn:float=dir.angle()+t*2.7
	canvas.draw_arc(p,10.6*s,turn-.95,turn+1.12,18,Color(ICE,alpha*.88),maxf(.75,1.4*s),true)
	canvas.draw_arc(p,13.2*s,turn+2.10,turn+3.46,15,Color(CYAN,alpha*.62),maxf(.65,1.15*s),true)

static func charge(canvas:CanvasItem,p:Vector2,facing:float,t:float,s:float)->Dictionary:
	var x:float=clampf(t,0,1);var dir:=Vector2(facing,0)
	var alpha:float=smoothstep(.03,.52,x);var k:float=s*lerpf(.27,.79,smoothstep(.03,.90,x))
	for j in 4:
		var angle:float=float(j)*TAU/4+x*2.15
		var q:Vector2=p+Vector2.from_angle(angle)*(4.0+15.0*(1.0-x))*s
		Brush.stamp(canvas,"spark",q,Vector2(10,3)*s,angle+.6,CYAN if j%2==0 else ICE,alpha*(.54+.12*j))
	_nucleus(canvas,p,dir,x,k,alpha*.90)
	return {"phase":"charge","center":p,"single_core":true,"radius":13.2*k,"alpha":alpha}

static func flight(canvas:CanvasItem,a:Vector2,b:Vector2,t:float,s:float)->Dictionary:
	var u:float=clampf(t,0,1);var p:Vector2=center(a,b,u,s);var dir:Vector2=(b-a).normalized()
	if dir.is_zero_approx():return {}
	var fade:float=pow(maxf(0.0,sin(PI*clampf(u*.94+.06,0.0,1.0))),.53)
	var k:float=s*lerpf(.26,1.0,smoothstep(.08,.31,u))
	# A single continuous comet wake, directed along the actually sampled
	# path and limited to the old projectile envelope; no second orb.
	var trail:float=minf(27*k,p.distance_to(a))
	Brush.stamp(canvas,"brush",p-dir*trail*.57,Vector2(33,13)*k,dir.angle(),INDIGO,fade*.65)
	Brush.stamp(canvas,"brush",p-dir*trail*.68,Vector2(29,7)*k,dir.angle(),CYAN,fade*.82)
	Brush.stamp(canvas,"brush",p-dir*trail*.46,Vector2(20,3.4)*k,dir.angle(),ICE,fade*.86)
	_nucleus(canvas,p,dir,u,k,fade)
	return {"phase":"flight","center":p,"single_core":true,"radius":13.2*k,"alpha":fade}

static func contact(canvas:CanvasItem,cue:Dictionary,p:Vector2,direction:Vector2,t:float,s:float)->Dictionary:
	# Miss and complete absorption remain on the existing verified paths.
	# A new effect is permitted only at this one real positive HP contact.
	if not bool(cue.get("contact",false)) or int(cue.get("damage",0))<=0 or str(cue.get("kind",""))!="attack":return {}
	var u:float=clampf(t,0,1);var a:float=pow(maxf(0,1-u),1.4)
	var dir:Vector2=direction.normalized()
	if dir.is_zero_approx():dir=Vector2.RIGHT
	Brush.stamp(canvas,"smoke",p,Vector2(39,44)*s*(.68+.46*u),dir.angle(),CYAN,a*.50)
	Brush.stamp(canvas,"spark",p,Vector2(23,10)*s,dir.angle(),WHITE,a*.92)
	# The same nucleus collapses into two short pressure-wave fragments
	# and outward sparks; none follow an opponent or imply another impact.
	var r:float=(9.0+20.0*u)*s;var ang:float=dir.angle()
	canvas.draw_arc(p,r,ang-1.10,ang+.66,20,Color(ICE,a*.86),maxf(.65,1.45*s*(1-u)),true)
	canvas.draw_arc(p,r*.81,ang+2.32,ang+3.63,16,Color(CYAN,a*.65),maxf(.65,1.1*s*(1-u)),true)
	for j in 5:
		var theta:float=ang-.92+float(j)*.46
		var q:Vector2=p+Vector2.from_angle(theta)*(4.0+21.0*u)*(1.0-.12*(j%2))*s
		Brush.stamp(canvas,"spark",q,Vector2(12.0*(1-.44*u),2.5)*s,theta,ICE if j%2==0 else WHITE,a*.81)
	return {"phase":"impact","center":p,"single_core":true,"radius":r,"alpha":a,"actual_hp_damage":cue.damage}
