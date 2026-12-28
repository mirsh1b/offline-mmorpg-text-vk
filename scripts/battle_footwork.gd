extends Node2D
## Presentation-only authored body pivots and ground pressure marks.
const Brush=preload("res://scripts/team_ability_brushes.gd")
const HEAVY=["shield_bash","great_swing","cleave","blood_rush"]
const QUICK=["quick_blade","hidden_blade","shadow_cut"]
const CAST=["arcane_orb","arcane_bolt","fire_wave"]
const BOW=["arrow","aim_arrow","volley_arrow"]
var frames:Dictionary={}
var mass:bool=false

func _ready()->void:
	z_index=0
	Brush.prepare()

# Different weight/acceleration, always the same checked floor segment.
static func strike(style:String,u:float)->float:
	u=clampf(u,0,1)
	if style in HEAVY:return smoothstep(.16,.88,u)
	if style in QUICK:return 1.0-pow(1.0-u,3.0)
	if style in CAST:return smoothstep(0,.84,u)
	return smoothstep(0,.74,u)*.77+smoothstep(.42,1.0,u)*.23

static func recoil(style:String)->float:
	if style in HEAVY:return .11
	if style in QUICK:return .06
	if style in BOW:return .045
	return .075

func set_frame(actor:int,event:int,style:String,phase:String,at:Vector2,axis:Vector2,u:float,span:float)->void:
	if event<0 or axis.is_zero_approx():return
	if frames.has(actor) and int(frames[actor].event)>event:return
	var limit:int=3 if mass else 4
	if not frames.has(actor) and frames.size()>=limit:frames.erase(frames.keys()[0])
	frames[actor]={"event":event,"style":style,"phase":phase,"at":at,"axis":axis,"u":clampf(u,0,1),"span":span}
	queue_redraw()

func retire(actor:int,event:int)->void:
	if frames.has(actor) and frames[actor].event==event:frames.erase(actor);queue_redraw()

func clear()->void:
	frames.clear();queue_redraw()

func _draw()->void:
	for f in frames.values():
		var style:String=f.style;var phase:String=f.phase;var at:Vector2=f.at
		var d:Vector2=f.axis;var u:float=f.u;var k:float=clampf(float(f.span)/132.0,.62,1.13)*(.70 if mass else 1.0)
		# Foot-bound marks behind the sprites. Never a target or extra attack.
		var a:float=sin(PI*u)*(.58 if phase=="strike" else .30)
		var axis:Vector2=Vector2(signf(d.x),clampf(d.y,-.35,.35)).normalized()
		if axis.is_zero_approx():axis=Vector2.RIGHT
		var ang:float=axis.angle()
		if style in CAST:
			var hue:Color=Color("be7850") if style=="fire_wave" else Color("709fbc")
			Brush.stamp(self,"smoke",at,Vector2(42,13)*k,0,hue,a*.48)
			for j in 3:
				var offset:Vector2=Vector2.from_angle(float(j)*TAU/3.0+u)*Vector2(20,5)*k
				Brush.stamp(self,"spark",at+offset,Vector2(9,2)*k,ang,hue.lightened(.32),a*.72)
		elif style in BOW:
			Brush.stamp(self,"brush",at-axis*7*k,Vector2(25,4)*k,ang,Color("a2b9a2"),a*.64)
		elif style in HEAVY:
			var pigment:=Color("b09d7d")
			Brush.stamp(self,"smoke",at-axis*13*k,Vector2(53,15)*k,ang,pigment,a*.85)
			for j in 3:
				var tail:Vector2=at-axis*(8.0+float(j)*8.0)*k+Vector2(0,float(j-1)*3*k)
				Brush.stamp(self,"brush",tail,Vector2(21.0-float(j)*3.0,4)*k,ang+float(j-1)*.075,pigment.lightened(.18),a*(.90-.17*j))
		elif style in QUICK:
			for j in 2:Brush.stamp(self,"brush",at-axis*(13.0+float(j)*7.0)*k+Vector2(0,3.0*j),Vector2(32-9*j,3)*k,ang,Color("b4b4c6"),a*(.84-.20*j))
		else:
			Brush.stamp(self,"smoke",at-axis*8*k,Vector2(32,10)*k,ang,Color("a8a393"),a*.78)
