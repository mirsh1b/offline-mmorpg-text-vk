extends RefCounted
## Defensive visual for a canonical, already emitted boss second-phase shield.
## No attack flash, new target, predicted phase or extra event. All pigment is
## drawn around the actual current recipient; nothing travels towards a foe.
const Brush=preload("res://scripts/team_ability_brushes.gd")

static func eligible(cue:Dictionary,mass:bool)->bool:
	return not mass and cue.get("kind")=="shield" and cue.get("style")=="phase_shield" and cue.get("actor")==cue.get("target") and not bool(cue.get("direct",false)) and int(cue.get("damage",-1))==0

static func paint(layer:CanvasItem,cue:Dictionary,at:Vector2,t:float,s:float,mass:bool)->bool:
	if not eligible(cue,mass):return false
	var u:float=clampf(t,0.0,1.0)
	var fade:float=(1.0-u)*smoothstep(0.0,.13,u)
	var radius:float=(29.0+25.0*smoothstep(0.0,.42,u))*s
	var lavender:=Color("d4b8ff");var cyan:=Color("c3edf5")
	# The barrier gathers upwards in interlocking glass ribs and then fades.
	# The existing painted brush mask supplies the softly textured edge,
	# while each bright rim stays narrow enough to show the approved boss.
	for k in range(6):
		var angle:float=k*TAU/6.0-u*.24
		var p:Vector2=at+Vector2.from_angle(angle)*Vector2(radius,radius*1.12)
		Brush.stamp(layer,"brush",p,Vector2(45.0,11.0)*s,angle+PI*.5,lavender,fade*.78)
		Brush.stamp(layer,"spark",p,Vector2(15.0,5.0)*s,angle+PI*.5,cyan,fade*.91)
	layer.draw_set_transform(at,0.0,Vector2(1.0,1.12))
	for k in range(3):
		var a:float=k*TAU/3.0+u*.36
		layer.draw_arc(Vector2.ZERO,radius,a,a+1.35,22,Color(lavender,fade*.24),5.0*s,true)
		layer.draw_arc(Vector2.ZERO,radius,a+.05,a+1.30,22,Color(cyan,fade*.88),1.3*s,true)
		layer.draw_arc(Vector2.ZERO,radius*.79,-a,-a+.80,16,Color(lavender,fade*.53),1.5*s,true)
	layer.draw_set_transform(Vector2.ZERO)
	return true
