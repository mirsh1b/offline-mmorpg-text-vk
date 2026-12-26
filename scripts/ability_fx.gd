extends Node2D
## Original procedural presentation only; never reads combat stats, Game,
## random numbers, future event arrays, targeting or reward state. One layer
## per arena, bounded clips, no reusable textures dependent on external art.
## Draw under nameplates so the 60-member view stays legible at x1/x8/x16.
const Painterly=preload("res://scripts/ability_painterly_fx.gd")
const MAX_CLIPS=24
const RANGED=["arcane_orb","fire_wave","arcane_bolt","arrow","aim_arrow","volley_arrow"]
const BLADES=["steel_slice","guard_cut","quick_blade","hidden_blade","shadow_cut","great_swing","cleave","blood_rush","hit"]
var clips:Array[Dictionary]=[]
var speed:float=1.0
var mass:bool=false
func _ready()->void:
	z_index=16
	set_process(false)
func set_speed(value:float)->void:speed=clampf(value,.25,16.0)
func clear()->void:
	clips.clear();set_process(false);queue_redraw()
func add_cue(cue:Dictionary,from:Vector2,to:Vector2,phase:String,scale_factor:float=1.0,visual_body:Node2D=null,visual_sprite:Sprite2D=null)->void:
	if cue.is_empty() or phase not in ["windup","impact","full"] or not from.is_finite() or not to.is_finite():return
	if phase=="windup" and not cue.get("direct",false):return
	var painted:bool=Painterly.enabled(cue) and not mass and phase!="full"
	if painted:
		Painterly.prepare()
		# The actual impact consumes its matching windup. This also keeps
		# compressed high-speed replay from showing past projectiles as new.
		if phase=="impact":
			for j in range(clips.size()-1,-1,-1):
				var old:Dictionary=clips[j]
				if old.phase=="windup" and Painterly.enabled(old.cue) and old.cue.get("visual_event_index",-1)==cue.get("visual_event_index",-2):clips.remove_at(j)
	var cap:int=12 if mass else MAX_CLIPS
	while clips.size()>=cap:clips.pop_front()
	var span:float=.30 if phase=="windup" else (.48 if phase=="full" else .42)
	if painted:span=clampf(float(cue.get("visual_windup_span",.24)),.08,.38) if phase=="windup" else .48
	elif Painterly.status_enabled(cue) and not mass:span=.48
	var clip:Dictionary={"cue":cue.duplicate(true),"a":from,"b":to,"phase":phase,"age":0.0,"span":span,"size":clampf(scale_factor,.42,1.5)}
	if painted and phase=="windup" and is_instance_valid(visual_body):
		clip["body"]=weakref(visual_body);clip["body_origin"]=visual_body.position
	if painted and phase=="windup" and is_instance_valid(visual_sprite):
		clip["sprite_anchor"]=weakref(visual_sprite)
		clip["sprite_local"]=visual_sprite.to_local(to_global(from))
	clips.append(clip)
	set_process(true);queue_redraw()
func _process(delta:float)->void:
	# High replay speed compresses movement, but a cue has at least ~100 ms
	# wall time. Oldest clips are evicted before new cues consume the arena.
	for i in range(clips.size()-1,-1,-1):
		var c:Dictionary=clips[i]
		# A prototype windup travels on the same presentation clock as the
		# actual event tween. At ×8/×16 it may be compressed into a brief
		# flash, but cannot trail behind after that event already impacts.
		var rate:float=speed if Painterly.enabled(c.cue) and c.phase=="windup" and not mass else minf(speed,float(c.span)/.10)
		c.age+=delta*rate
		if float(c.age)>=float(c.span):clips.remove_at(i)
	queue_redraw()
	if clips.is_empty():set_process(false)
func _alpha(c:Color,a:float)->Color:return Color(c,clampf(a,0.0,1.0))
func _arc(p:Vector2,r:float,start:float,end:float,c:Color,w:float)->void:
	draw_arc(p,r,start,end,28,c,w,true)
func _glow_line(a:Vector2,b:Vector2,c:Color,w:float,alpha:float)->void:
	draw_line(a,b,_alpha(c,alpha*.20),w*3.0,true)
	draw_line(a,b,_alpha(c,alpha*.80),w,true)
	draw_line(a,b,_alpha(c.lightened(.75),alpha*.85),maxf(1.0,w*.35),true)
func _poly_ring(p:Vector2,r:float,sides:int,angle:float,c:Color,w:float,alpha:float)->void:
	var points:=PackedVector2Array()
	for i in range(sides+1):points.append(p+Vector2.from_angle(angle+TAU*float(i)/sides)*r)
	draw_polyline(points,_alpha(c,alpha),w,true)
func _sparks(p:Vector2,c:Color,t:float,s:float,count:int,angle:float=0.0)->void:
	for i in count:
		var dir:=Vector2.from_angle(angle+float(i)*TAU/count+(i%2)*.24)
		var at:=p+dir*(8.0+42.0*t)*s
		_glow_line(at-dir*(6.0+5.0*t)*s,at,c,1.9*s,(1.0-t)*.85)
func _draw_projectile(style:String,a:Vector2,b:Vector2,t:float,s:float,c:Color,external_arrow:bool=false)->void:
	var dir:Vector2=(b-a).normalized()
	if dir.is_zero_approx():return
	var n:=dir.orthogonal();var bowed:float=0.0 if style in ["arcane_bolt","aim_arrow"] else -10.0*s*sin(PI*t)
	var p:Vector2=a.lerp(b,clampf(t,0.0,1.0))+Vector2(0,bowed)
	var fade:float=sin(PI*clampf(t*.85+.08,0.0,1.0))
	match style:
		"arcane_orb":
			_glow_line(p-dir*44.0*s,p,c,7.0*s,fade)
			draw_circle(p,12*s,_alpha(c,.25*fade));draw_circle(p,7*s,_alpha(c.lightened(.65),.9*fade))
			_arc(p,16*s,t*TAU,t*TAU+PI*1.35,_alpha(c,fade),2*s)
		"fire_wave":
			for i in range(3):
				var center:Vector2=p-dir*float(i)*17.0*s
				_arc(center,(17.0+i*5.0)*s,dir.angle()-.9,dir.angle()+.9,_alpha(c.lightened(.18*(2-i)),fade*(1.0-.17*i)),(8.0-i*2.0)*s)
			_glow_line(p-dir*40*s,p,c,4*s,fade)
		"arcane_bolt":
			_glow_line(p-dir*65*s,p,c,4*s,fade)
			_poly_ring(p,10*s,4,t*TAU,c,2*s,fade)
		_:
			if external_arrow:
				# Existing equipped bow arrow already flies; supporting trail only.
				var length:float=(52.0 if style=="aim_arrow" else 24.0)*s
				_glow_line(p-dir*length,p-dir*8*s,c,1.8*s,fade*.75)
				if style=="volley_arrow":
					for i in 2:_arc(p-dir*(12.0+i*10.0)*s,(6.0+i*3.0)*s,dir.angle()+PI*.7,dir.angle()+PI*1.3,_alpha(c,fade*.65),1.5*s)
				return
			# One shaft per actual event. Volley has a teal woven trail, not
			# additional phantom arrows or implied targets.
			var length:float=(52.0 if style=="aim_arrow" else 33.0)*s
			_glow_line(p-dir*length,p,c,2.1*s,fade)
			draw_colored_polygon(PackedVector2Array([p+dir*6*s,p-dir*6*s+n*5*s,p-dir*6*s-n*5*s]),_alpha(c.lightened(.75),fade))
			for sign_value in [-1,1]:_glow_line(p-dir*length+n*float(sign_value)*5*s,p-dir*(length-10*s),c,1.4*s,fade)
			if style=="volley_arrow":
				for i in range(2):_arc(p-dir*(14.0+i*12.0)*s,(6.0+i*4.0)*s,dir.angle()+PI*.72,dir.angle()+PI*1.28,_alpha(c,fade*.55),1.5*s)
func _draw_blade(style:String,p:Vector2,dir:Vector2,t:float,s:float,c:Color,alpha:float)->void:
	var angle:float=dir.angle();var spin:float=lerpf(-1.07,.6,t)
	var w:float=3.0;var r:float=27.0;var span:float=1.55
	match style:
		"guard_cut":r=22;span=1.1;w=4
		"quick_blade":r=24;span=.95;w=2.3
		"hidden_blade":r=31;span=.72;w=3
		"shadow_cut":r=26;span=1.3;w=3.5
		"great_swing":r=35;span=1.8;w=5
		"cleave":r=41;span=2.25;w=6
		"blood_rush":r=36;span=1.5;w=5.5
	var start:float=angle+spin-span*.5;var finish:float=start+span
	_arc(p,r*s,start,finish,_alpha(c,alpha*.18),w*3*s)
	_arc(p,r*s,start,finish,_alpha(c,alpha*.95),w*s)
	_arc(p,(r-3)*s,start+.1,finish-.1,_alpha(c.lightened(.65),alpha*.8),maxf(1.0,w*.35*s))
	if style in ["quick_blade","cleave","blood_rush"]:_arc(p,(r*.68)*s,angle-spin-.6,angle-spin+.72,_alpha(c.lightened(.36),alpha*.8),maxf(1.0,w*.55*s))
	if style=="hidden_blade":_glow_line(p-dir*15*s+dir.orthogonal()*12*s,p+dir*20*s-dir.orthogonal()*14*s,c,2*s,alpha)
func _draw_status(style:String,p:Vector2,t:float,s:float,c:Color,alpha:float)->void:
	var r:float=(15+18*t)*s
	match style:
		"guard_on","shield_on","phase_shield","shield_off","guard_off","shield_bash":
			var rr:float=(29 if style in ["shield_on","phase_shield","guard_on"] else 22)*s
			_poly_ring(p,rr,6,t*.25,c,3*s,alpha)
			_poly_ring(p,rr*.84,6,-t*.30,c.lightened(.5),1.5*s,alpha*.75)
			for i in 6:_glow_line(p+Vector2.from_angle(float(i)*TAU/6)*rr*.3,p+Vector2.from_angle(float(i)*TAU/6)*rr,c,1*s,alpha*.36)
		"shadow_on","shadow_off":
			for i in 3:_arc(p+Vector2(-i*7*s,i*4*s),r+i*3*s,t*TAU+i*1.3,t*TAU+i*1.3+PI,_alpha(c,alpha*(1.0-i*.22)),3*s)
		"rage_on","rage_off":
			_poly_ring(p,r,5,t*1.3,c,3*s,alpha)
			_sparks(p,c,t,s,7)
		"mark":
			_arc(p,19*s,0,TAU,_alpha(c,alpha),2*s)
			for i in 4:
				var d:=Vector2.from_angle(i*PI*.5);_glow_line(p+d*15*s,p+d*29*s,c,2*s,alpha)
		"stun":
			for i in 3:
				var at:=p+Vector2.from_angle(t*TAU+i*TAU/3)*Vector2(19,9)*s-Vector2(0,19*s)
				_poly_ring(at,5*s,4,PI*.25,c,2*s,alpha)
		"bleed","burn","wither","dot":
			for i in 5:
				var x:float=float(i-2)*7.0*s;var y:float=(t*25.0 if style=="bleed" else -t*26.0)*s
				var at:=p+Vector2(x,y+cos(i*2.1+t*TAU)*6*s)
				if style=="wither":_poly_ring(at,4*s,4,t*2,c,1.6*s,alpha)
				else:_glow_line(at+Vector2(0,5*s),at,c,2*s,alpha)
		"heal":
			for i in 3:
				var at:=p+Vector2((i-1)*13*s,-t*29*s);_glow_line(at-Vector2(5*s,0),at+Vector2(5*s,0),c,2*s,alpha);_glow_line(at-Vector2(0,5*s),at+Vector2(0,5*s),c,2*s,alpha)
		"reflect":
			for i in 5:
				var d:=Vector2.from_angle(float(i)*TAU/5);_glow_line(p+d*11*s,p+d*r,c,2.5*s,alpha)
		"forfeit":
			# Non-damaging, retreat/neutral marker only.
			_arc(p,r,PI,TAU,_alpha(c,alpha*.6),2*s)
		_:
			_arc(p,r,t*1.3,t*1.3+TAU,_alpha(c,alpha),2*s)
func _draw_passive(p:Dictionary,at:Vector2,t:float,s:float)->void:
	var alpha:float=(1.0-t)*.65
	match str(p.get("style","")):
		"cold_focus":_poly_ring(at-Vector2(0,25*s),8*s,4,PI*.25,Color("dcb7ff"),1.6*s,alpha)
		"arcane_pen":_arc(at,20*s,t*TAU,t*TAU+PI*.8,_alpha(Color("8dd5ff"),alpha),1.5*s)
		"keen_eye":
			# Always-on archer accuracy modifier, NOT a target-mark proc.
			var eye:=at-Vector2(0,23*s);_arc(eye,6*s,0,TAU,_alpha(Color("ffe6a1"),alpha),1.4*s)
		"rage_gain":
			# Only actual before/post rage deltas enter this cue.
			var n:int=clampi(int(p.get("rage",0)),0,3)
			for i in n:draw_circle(at+Vector2((i-1)*7*s,-28*s),2.1*s,_alpha(Color("f48485"),alpha))

func _draw()->void:
	for clip in clips:
		var cue:Dictionary=clip.cue;var style:String=cue.style;var kind:String=cue.kind
		var a:Vector2=clip.a;var b:Vector2=clip.b;var s:float=clip.size;var c:Color=cue.color
		var t:float=clampf(float(clip.age)/float(clip.span),0.0,1.0);var fade:float=1.0-t
		var phase:String=clip.phase;var dir:Vector2=(b-a).normalized()
		var is_miss:bool=kind=="miss";var direct:bool=cue.direct
		if Painterly.enabled(cue) and not mass and phase!="full":
			if phase=="windup":
				var body_ref:WeakRef=clip.get("body")
				var body:Node2D=body_ref.get_ref() if body_ref!=null else null
				if is_instance_valid(body):
					a+=body.position-Vector2(clip.body_origin)
					# Small floor-bound weight dust only from actual horizontal
					# motion; not a fake gait, strike or floating decal.
					if absf(body.position.x-Vector2(clip.body_origin).x)>4.0:
						Painterly.stamp(self,"smoke",body.position+Vector2(-float(cue.visual_facing)*8.0,1.0),Vector2(33.0,6.0)*s,0.0,Color("776f63"),sin(PI*t)*.34)
				var anchor:WeakRef=clip.get("sprite_anchor")
				var sprite:Sprite2D=anchor.get_ref() if anchor!=null else null
				if is_instance_valid(sprite):a=to_local(sprite.to_global(Vector2(clip.sprite_local)))
				Painterly.windup(self,cue,a,b,t,s)
			else:
				for passive in cue.get("passives",[]):
					if passive is Dictionary:Painterly.passive(self,passive,a if passive.get("at")=="actor" else b,t,s)
				Painterly.impact(self,cue,a,b,t,s)
			continue
		if Painterly.status_enabled(cue) and not mass and phase!="windup":
			for passive in cue.get("passives",[]):
				if passive is Dictionary:Painterly.passive(self,passive,a if passive.get("at")=="actor" else b,t,s)
			Painterly.status(self,cue,b,t,s)
			continue
		# Windup never draws a future hit, block, crit, status or damage.
		if phase=="windup" or (phase=="full" and direct and t<.44):
			var progress:float=t if phase=="windup" else t/.44
			if style in RANGED:_draw_projectile(style,a,b,progress,s,c,bool(cue.get("external_arrow",false)))
			elif direct:
				if style=="shield_bash":_draw_status("shield_bash",a+dir*15*s,progress,s,c,sin(PI*progress)*.9)
				else:
					_draw_blade(style,a+dir*14*s,dir,progress,s,c,sin(PI*progress)*.9)
					if style=="shadow_cut":
						for i in 2:_arc(a-dir*(12.0+i*10.0)*s,(15.0+i*4.0)*s,dir.angle()+PI*.55,dir.angle()+PI*1.45,_alpha(c,sin(PI*progress)*.44),2*s)
			continue
		if phase=="full" and direct:t=clampf((t-.44)/.56,0.0,1.0);fade=1.0-t
		for passive in cue.get("passives",[]):
			if passive is Dictionary:_draw_passive(passive,a if passive.get("at")=="actor" else b,t,s)
		if is_miss:
			# Miss is evasive/noncontact, not a red impact on the target.
			_arc(b+dir.orthogonal()*13*s,(18+16*t)*s,dir.angle()+.2,dir.angle()+PI*.8,_alpha(Color("c9d9e8"),fade*.85),2*s);continue
		if direct and cue.contact:
			if cue.damage>0:
				if style in BLADES:_draw_blade(style,b-dir*12*s,dir,t,s,c,fade)
				elif style=="shield_bash":_draw_status(style,b-dir*8*s,t,s,c,fade)
				elif style in RANGED:_sparks(b,c,t,s,6 if mass else 10,dir.angle())
				if cue.crit:_sparks(b,Color("ffdf91"),t,s,5)
			if cue.absorbed>0:_draw_status("shield_bash",b,t,s,Color("9bdcf7"),fade)
		elif direct:continue
		else:
			_draw_status(style,b,t,s,c,fade)
			if cue.absorbed>0:_draw_status("shield_bash",b,t,s,Color("9bdcf7"),fade)
