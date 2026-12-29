extends Node2D
## Actual named Team/manual presentation only. The caller must pass the
## exact entered raw event index, actor/target class and committed cue.
## Windup progress is driven by the existing event Tween, not another clock.
## No new event, HP, targeting, RNG, saved or world state.
const Art=preload("res://scripts/art.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const Geometry=preload("res://scripts/team_archer_release.gd")
const Brush=preload("res://scripts/team_ability_brushes.gd")
const Shape=preload("res://scripts/ability_motion_shapes.gd")
const Presentation=preload("res://scripts/ability_event_presentation.gd")
const ContactArt=preload("res://scripts/battle_impact_art.gd")
const ArcaneOrb=preload("res://scripts/arcane_orb_visual.gd")
# anticipation, strike, hold, recovery, rest, back-step, backward lean,
# forward lean, contact gap, FX scale.
const PROFILES={
	"steel_slice":[.105,.160,.070,.215,.060,10.0,.085,.115,7.0,.91],
	"shield_bash":[.125,.145,.105,.260,.075,14.0,.095,.135,4.0,1.10],
	"guard_cut":[.080,.145,.065,.185,.060,5.0,.045,.080,12.0,.80],
	"quick_blade":[.055,.112,.040,.150,.045,8.0,.060,.155,6.0,.88],
	"hidden_blade":[.090,.105,.065,.180,.055,12.0,.095,.145,5.0,.96],
	"shadow_cut":[.120,.105,.055,.190,.060,16.0,.075,.105,8.0,1.00],
	"arcane_orb":[.100,.193,.055,.175,.070,4.0,.050,.065,0.0,.88],
	"fire_wave":[.145,.220,.085,.200,.080,5.0,.070,.085,0.0,1.00],
	"arcane_bolt":[.090,.165,.045,.160,.070,3.0,.040,.045,0.0,.86],
	"great_swing":[.172,.174,.098,.244,.065,14.0,.105,.115,7.0,1.03],
	"cleave":[.205,.185,.115,.265,.075,18.0,.130,.150,4.0,1.14],
	"blood_rush":[.087,.136,.080,.228,.060,10.0,.065,.185,5.0,1.12],
	"arrow":[.125,.210,.045,.125,.060,0.0,.035,.025,0.0,.85],
	"aim_arrow":[.245,.180,.070,.165,.065,0.0,.060,.015,0.0,1.03],
	"volley_arrow":[.090,.175,.045,.118,.045,0.0,.025,.048,0.0,.91]
}
static func profile(style:String)->Dictionary:
	if not PROFILES.has(style):return {}
	var p:Array=PROFILES[style]
	return {"anticipation":p[0],"strike":p[1],"hold":p[2],"recovery":p[3],"rest":p[4],"back":p[5],"lean_back":p[6],"lean_forward":p[7],"gap":p[8],"fx_scale":p[9]}

var clips:Array[Dictionary]=[]
var mass:bool=false
var speed:float=1.0

func _ready()->void:
	z_index=16
	set_process(false)

func set_speed(value:float)->void:speed=clampf(value,.25,16.0)

static func named(cue:Dictionary,row:Dictionary)->bool:
	var skill:String=str(cue.get("skill",""))
	return not cue.is_empty() and bool(cue.get("direct",false)) and cue.get("kind") in ["attack","miss"] and cue.get("actor")!=cue.get("target") and Presentation.DIRECT.has(skill) and Presentation.DIRECT[skill][0]==row.get("class_id") and Presentation.DIRECT[skill][1]==cue.get("style") and PROFILES.has(str(cue.get("style","")))

static func entered(es:Array,next_index:int,index:int,ev:Dictionary,cue:Dictionary,row:Dictionary,target:Dictionary)->bool:
	return index>=0 and index<next_index and index<es.size() and es[index]==ev and named(cue,row) and ev.get("actor")==cue.get("actor") and ev.get("target")==cue.get("target") and ev.get("kind")==cue.get("kind") and ev.get("skill")==cue.get("skill") and row.get("index")==cue.get("actor") and target.get("index")==cue.get("target") and int(row.get("hp",0))>0

# Only the exact existing approved pose (not a guessed raster/source).
# A mask is weapon art, whereas shield/caster/legacy melee fallback is
# explicitly a sampled body/arm-height contour, never a named fake weapon.
static func source(stage:Node2D,sprite:Sprite2D,row:Dictionary,size:int,style:String)->Dictionary:
	if not is_instance_valid(sprite) or not is_instance_valid(stage) or sprite.texture==null or Grounded.planted_error(sprite)>.05:return {}
	var skin:int=int(row.get("avatar",0));var pose:String=""
	for candidate in ["attack","cast","idle"]:
		var tex:Texture2D=Art.base_sprite(row,size,skin) if candidate=="idle" else (Art.sprite_pose(row,candidate,size,skin) if Art.has_pose(row,candidate,skin) else null)
		if tex!=null and sprite.texture==tex:pose=candidate;break
	if pose.is_empty():return {}
	var face:float=-1.0 if sprite.flip_h else 1.0
	var fallback:Vector2=stage.to_local(sprite.to_global(Vector2.ZERO))
	var point:Dictionary={}
	var origin_kind:String=""
	if style in Brush.BLADES and not bool(row.get("is_enemy",false)):
		point=Brush.weapon_anchor(stage,sprite,row,size,pose,"blade",fallback)
		if float(point.get("alpha",0.0))>=.44:origin_kind="weapon_mask"
	if origin_kind.is_empty():
		if style in Brush.RANGED and not style in Brush.ARCHER:
			# Idle is the reviewed mage source. A rare alternate cast pose
			# must still sample its actual visible contour, not idle geometry.
			point=Brush.casting_hand(stage,sprite,row,size,face,fallback) if pose=="idle" else Brush.silhouette_contact(stage,sprite,fallback,-face)
			origin_kind="arm_height_contour"
		else:
			var torso:Vector2=Brush.torso_point(stage,sprite,row,size,pose,face,fallback)
			point=Brush.silhouette_contact(stage,sprite,torso,-face);origin_kind="body_contour"
	var p:Vector2=point.get("point",fallback)
	if float(point.get("alpha",0.0))<.44 or Geometry._alpha_at(stage,sprite,p)<.44:return {}
	var result:Dictionary={"point":p,"alpha":float(point.alpha),"kind":origin_kind,"pose":pose,"face":face}
	if origin_kind=="weapon_mask" and str(row.get("class_id",""))=="assassin":
		var rear:Dictionary=Brush.weapon_anchor(stage,sprite,row,size,pose,"rear_blade",fallback)
		var rear_at:Vector2=rear.get("point",p)
		# A second wake only when the two actual mask locations are
		# separated across the visible torso and the actual raster is opaque.
		if float(rear.get("alpha",0.0))>=.44 and absf(p.x-rear_at.x)>=18.0 and Geometry._alpha_at(stage,sprite,rear_at)>=.44:
			result["secondary"]=rear_at
	return result

static func landing(stage:Node2D,target_sprite:Sprite2D,target_body:Node2D,target_size:float,source_info:Dictionary,cue:Dictionary,margin:float=0.0)->Dictionary:
	if source_info.is_empty() or not is_instance_valid(target_sprite) or not is_instance_valid(target_body) or Grounded.planted_error(target_sprite)>.05:return {}
	var a:Vector2=source_info.point
	var desired:Vector2=target_body.position-Vector2(0,target_size*.48)
	if str(cue.style) in Brush.BLADES:
		# Blade-height contact on the actual opposing opaque contour.
		var foot:Vector2=stage.to_local(target_sprite.to_global(Vector2(target_sprite.get_meta("foot_offset",Vector2.ZERO))))
		desired.y=clampf(a.y,foot.y-target_size*.67,foot.y-maxf(5.0,target_size*.04))
	var hit:Dictionary=Geometry.landing(stage,target_sprite,a,desired,str(cue.kind)=="miss",margin)
	if hit.is_empty():return {}
	hit["from"]=a;hit["source_alpha"]=float(source_info.alpha);hit["source_kind"]=source_info.kind
	if source_info.has("secondary"):hit["secondary"]=source_info.secondary
	return hit

static func melee_reaches(anchors:Dictionary,scale_factor:float)->bool:
	# A true committed damage label may occur even if crowded formation
	# motion cannot stage a convincing contact. Omit the flourish then.
	if anchors.is_empty():return false
	return Vector2(anchors.from).distance_to(Vector2(anchors.to))<=maxf(24.0,46.0*scale_factor)

static func _matching(index:int,cue:Dictionary,anchors:Dictionary)->bool:
	return index>=0 and not anchors.is_empty() and anchors.get("event")==index and anchors.get("actor")==cue.get("actor") and anchors.get("target")==cue.get("target") and anchors.get("kind")==cue.get("kind") and anchors.get("skill")==cue.get("skill")

func _trim()->void:
	var limit:int=3 if mass else 6
	while clips.size()>=limit:
		var old:int=-1
		for i in clips.size():
			if clips[i].phase=="impact":old=i;break
		clips.remove_at(old if old>=0 else 0)

func clear()->void:
	clips.clear();set_process(false);queue_redraw()

func retire(index:int)->void:
	for i in range(clips.size()-1,-1,-1):
		if int(clips[i].index)==index and str(clips[i].phase) in ["windup","anticipation"]:clips.remove_at(i)
	queue_redraw()

# No future crit/damage color in windup. One arrow tail is tied to the
# already launched true BowVFX and cannot instantiate another shaft.
func anticipate(index:int,cue:Dictionary,source_info:Dictionary,source_sprite:Sprite2D,scale_factor:float)->bool:
	if index<0 or source_info.is_empty() or float(source_info.get("alpha",0.0))<.44 or not is_instance_valid(source_sprite):return false
	var stage:Node2D=get_parent() as Node2D
	var p:Vector2=source_info.point
	if Geometry._alpha_at(stage,source_sprite,p)<.44:return false
	retire(index);_trim();Brush.prepare()
	var clean:Dictionary=cue.duplicate(true)
	clean.merge({"crit":false,"damage":0,"absorbed":0,"contact":false,"passives":[]},true)
	var c:Dictionary={"index":index,"cue":clean,"phase":"anticipation","progress":0.0,"size":clampf(scale_factor,.40,.60 if mass else 1.0),"source":weakref(source_sprite),"texture":source_sprite.texture,"local":source_sprite.to_local(stage.to_global(p)),"face":-1.0 if source_sprite.flip_h else 1.0}
	if source_info.has("secondary"):c["secondary_local"]=source_sprite.to_local(stage.to_global(Vector2(source_info.secondary)))
	clips.append(c);queue_redraw()
	return true

func begin(index:int,cue:Dictionary,anchors:Dictionary,scale_factor:float,source_sprite:Sprite2D=null,target_sprite:Sprite2D=null,arrow:bool=false)->bool:
	if not _matching(index,cue,anchors) or not is_instance_valid(target_sprite):return false
	if float(anchors.get("source_alpha",0.0))<.44 or not Geometry.impact_verified(get_parent() as Node2D,target_sprite,anchors):return false
	if not arrow and not is_instance_valid(source_sprite):return false
	if not arrow and str(cue.style) in Brush.ARCHER:return false
	if arrow and not str(cue.style) in Brush.ARCHER:return false
	retire(index);_trim();Brush.prepare()
	var clean:Dictionary=cue.duplicate(true);clean["crit"]=false;clean["damage"]=0;clean["absorbed"]=0;clean["contact"]=false;clean["passives"]=[]
	clean["visual_facing"]=signf(Vector2(anchors.to).x-Vector2(anchors.from).x)
	var clip:Dictionary={"index":index,"cue":clean,"anchors":anchors.duplicate(true),"phase":"windup","progress":0.0,"size":clampf(scale_factor,.40,.60 if mass else 1.0),"arrow":arrow,"target":weakref(target_sprite),"valid":true}
	if not arrow and not str(clean.style) in Brush.RANGED:
		clip["source"]=weakref(source_sprite);clip["texture"]=source_sprite.texture;clip["local"]=source_sprite.to_local(to_global(Vector2(anchors.from)))
		if anchors.has("secondary"):clip["secondary_local"]=source_sprite.to_local(to_global(Vector2(anchors.secondary)))
	clips.append(clip);queue_redraw()
	return true

func flight_valid(index:int)->bool:
	for c in clips:
		if int(c.index)==index and c.phase=="windup":return bool(c.valid)
	return false

func progress(index:int,u:float)->void:
	for c in clips:
		if int(c.index)!=index or not c.phase in ["windup","anticipation"]:continue
		c.progress=clampf(u,0.0,1.0)
		if c.phase=="anticipation":continue
		if str(c.cue.kind)=="miss" and str(c.cue.style) in Brush.RANGED:
			var target:Sprite2D=c.target.get_ref() as Sprite2D
			var center:Vector2=_ranged_center(str(c.cue.style),c.anchors.from,c.anchors.to,float(c.progress),float(c.size))
			if not is_instance_valid(target) or not Geometry.flight_clear(get_parent() as Node2D,target,center,Vector2(c.anchors.direction)):c.valid=false
	queue_redraw()

# The caller has already consumed the actual raw prefix (or is at the
# exact sequential impact boundary). This only accepts verified opaque
# contact/clearance, and never modifies a row or synthesizes damage.
func impact(index:int,cue:Dictionary,anchors:Dictionary,scale_factor:float,target_sprite:Sprite2D)->void:
	retire(index)
	if not _matching(index,cue,anchors) or not is_instance_valid(target_sprite) or float(anchors.get("source_alpha",0.0))<.44:return
	for c in clips:
		if int(c.index)==index and c.phase=="impact":return
	if not Geometry.impact_verified(get_parent() as Node2D,target_sprite,anchors):return
	if mass and clips.size()>=3 and not clips.any(func(c):return c.phase=="impact"):return
	if str(cue.kind)!="miss" and not bool(cue.get("contact",false)):return
	if not str(cue.style) in Brush.RANGED and not melee_reaches(anchors,scale_factor):return
	# Two small, short highlights at most in mass; no rich mass flight,
	# no extra particles for every one of the six events in a batch.
	_trim();Brush.prepare()
	var actual:Dictionary=cue.duplicate(true);actual["visual_facing"]=signf(Vector2(anchors.to).x-Vector2(anchors.from).x)
	var span:float=.24 if mass else .36
	if not mass:
		match str(cue.style):
			"quick_blade","arrow","volley_arrow":span=.29
			"hidden_blade","aim_arrow":span=.32
			"shield_bash","arcane_orb","fire_wave":span=.40
			"great_swing","cleave","blood_rush":span=.43
	clips.append({"index":index,"cue":actual,"anchors":anchors.duplicate(true),"phase":"impact","age":0.0,"span":span,"size":clampf(scale_factor,.36,.60 if mass else 1.0)})
	set_process(true);queue_redraw()

func _process(delta:float)->void:
	# Only aftermath has its own cosmetic decay; no windup or gameplay time.
	var live:bool=false
	for i in range(clips.size()-1,-1,-1):
		var c:Dictionary=clips[i]
		if c.phase!="impact":continue
		c.age+=delta*minf(speed,float(c.span)/.10)
		if float(c.age)>=float(c.span):clips.remove_at(i)
		else:live=true
	queue_redraw()
	if not live:set_process(false)

func _ranged_center(style:String,a:Vector2,b:Vector2,t:float,s:float)->Vector2:
	if style=="arcane_orb":return ArcaneOrb.center(a,b,t,s)
	if style=="fire_wave":return a.lerp(b,pow(t,.70))+Vector2(0,-9*s*sin(PI*t))
	if style=="arcane_bolt":return a.lerp(b,pow(t,.70))
	return a.lerp(b,t)

func _draw()->void:
	var stage:Node2D=get_parent() as Node2D
	if not is_instance_valid(stage):return
	for c in clips:
		var cue:Dictionary=c.cue;var s:float=c.size
		if c.phase=="anticipation":
			var actor_sprite:Sprite2D=c.source.get_ref() as Sprite2D
			if not is_instance_valid(actor_sprite) or actor_sprite.texture!=c.texture:continue
			var point:Vector2=to_local(actor_sprite.to_global(c.local))
			var second:Variant=to_local(actor_sprite.to_global(c.secondary_local)) if c.has("secondary_local") else null
			if not mass and cue.style=="arcane_orb":c["rendered_arcane_orb"]=ArcaneOrb.charge(self,point,float(c.face),float(c.progress),s)
			else:Shape.charge(self,str(cue.style),point,float(c.face),float(c.progress),s,second)
			continue
		var a:Vector2=c.anchors.from;var b:Vector2=c.anchors.to
		if c.phase=="windup":
			var target:Sprite2D=c.target.get_ref() as Sprite2D
			if not is_instance_valid(target) or not bool(c.valid):continue
			var t:float=float(c.progress)
			var ranged:bool=str(cue.style) in Brush.RANGED
			var secondary:Variant=null
			if c.has("source"):
				var source_sprite:Sprite2D=c.source.get_ref() as Sprite2D
				if not is_instance_valid(source_sprite) or source_sprite.texture!=c.texture:continue
				a=to_local(source_sprite.to_global(c.local))
				if c.has("secondary_local"):secondary=to_local(source_sprite.to_global(c.secondary_local))
			if str(cue.kind)=="miss":
				var center:Vector2=_ranged_center(str(cue.style),a,b,t,s) if ranged else a
				# Full moving flame envelope or weapon pigment, not only
				# centerline. Dynamic target pose can suppress a stale whiff.
				var clearance:float=Geometry.clearance(stage,target,center,Vector2(c.anchors.direction))
				var required:float=44.0 if ranged else maxf(44.0,85.0*s)
				if clearance<required:c.valid=false;continue
			# New continuous ribbon from a verified real blade. Unverified
			# shield/body contours and ranged projectiles retain known shape.
			var painted:bool=false
			if mass and ranged:
				# Compact selected projectile/tail, not another shaft.
				var center:Vector2=_ranged_center(str(cue.style),a,b,t,s)
				var dir:Vector2=(b-a).normalized()
				var alpha:float=sin(PI*clampf(t*.94+.06,0.0,1.0))
				var span:float=42.0 if cue.style=="fire_wave" else 26.0
				Brush.stamp(self,"brush",center-dir*span*.42*s,Vector2(span,6.0)*s,dir.angle(),cue.color,alpha*.85)
				if not bool(c.arrow):Brush.stamp(self,"spark",center,Vector2(15,9)*s,dir.angle(),cue.color.lightened(.5),alpha*.9)
				continue
			if not mass and cue.style=="arcane_orb":
				c["rendered_arcane_orb"]=ArcaneOrb.flight(self,a,b,t,s)
				continue
			if str(c.anchors.get("source_kind",""))=="weapon_mask":painted=Shape.sweep(self,str(cue.style),a,float(cue.visual_facing),t,s,secondary)
			if not painted:Brush.windup(self,cue,a,b,t,s)
		else:
			var t:float=clampf(float(c.age)/float(c.span),0.0,1.0)
			# This clip has passed matching/entered-event/opaque contact gates.
			# No miss, anticipation, new damage or new projectile here.
			if ContactArt.paint(self,cue,b,Vector2(c.anchors.direction),t,s,mass):
				c["original_impact_painted"]=ContactArt.cell(cue)
			if mass:
				# Already-verified exact local target pigment; distinct class
				# signature without extra projectile, unearned hit or crowd wash.
				Brush.compact_impact(self,cue,b,Vector2(c.anchors.direction),t,s)
				continue
			for passive in cue.get("passives",[]):
				if passive is Dictionary:Brush.passive(self,passive,a if passive.get("at")=="actor" else b,t,s)
			if cue.style=="arcane_orb":
				var arcane:Dictionary=ArcaneOrb.contact(self,cue,b,Vector2(c.anchors.direction),t,s)
				if not arcane.is_empty():c["rendered_arcane_orb"]=arcane;continue
			if not Shape.contact(self,cue,b,Vector2(c.anchors.direction),t,s):Brush.impact(self,cue,a,b,t,s)
