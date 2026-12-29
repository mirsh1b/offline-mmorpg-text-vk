extends "res://tests/visualfix_native_capture_q06.gd"
## Real newly created Warrior. The actual entered ability, planted approved
## artwork, existing renderer and native Game/Main receipt are observed.
const Art=preload("res://scripts/art.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const TeamVisual=preload("res://scripts/team_ability_visual.gd")
const Geometry=preload("res://scripts/team_archer_release.gd")
var _baseline_observe:bool=false
var _miss_fixture:bool=false
var _phase_frames:Dictionary={}
var _phase_order:Array=[]
var _event_index:int=-1
var _event_damage:int=-1
var _max_ground_error:float=0.0
var _max_travel:float=0.0
var _actual_label:bool=false
var _recovered:bool=false
var _later_reply:bool=false
var _early_reply:bool=false
var _landing_verified:bool=false
var _ready_during_motion:bool=false
var _positive_on_miss:bool=false
var _closest_miss_clearance:float=INF
var _stroke_verified:bool=false
var _depth_verified:bool=false
var _reply_label:bool=false
var _reflect_seen:bool=false
var _last_frame:int=-1

func _initialize()->void:
	_baseline_observe="--baseline-observe" in OS.get_cmdline_user_args()
	_miss_fixture="--miss-fixture" in OS.get_cmdline_user_args()
	super._initialize()

func _record(phase:String,record:Dictionary)->void:
	if _phase_frames.has(phase):return
	var f:TeamBattleView=_field()
	var geometry:Dictionary=_geometry.inspect(f,"steel-"+phase,_strict,_strict)
	if not _baseline_observe:ck(geometry.get("ok",false),"independent native geometry during steel "+phase)
	record["geometry"]=geometry
	if _write_frame("steel-"+phase):
		_phase_order.append(phase);_phase_frames[phase]=record
		print("Q03_STEEL_FRAME ",phase," ",JSON.stringify(record))

func _native_frame()->void:
	if not _capture_impact:return
	var f:TeamBattleView=_field()
	if not is_instance_valid(f):return
	var snap:Dictionary=game.manual_state()
	if f.event_ndx!=snap.get("events",[]).size() or f.events!=snap.get("events",[]) or f.events.size()<=_initial_count:return
	for i in range(_initial_count,f.events.size()):
		var ev:Dictionary=f.events[i]
		if ev.get("actor")==0 and ev.get("skill")=="Удар" and ev.get("kind") in ["attack","miss"]:
			_event_index=i;_event_damage=int(ev.damage);break
	if _event_index<0:return
	var frame:int=Engine.get_process_frames()
	if frame<=_last_frame:return
	_last_frame=frame
	var actual:Dictionary=f.events[_event_index];var body:Node2D=f.bodies[0]
	var sprite:Sprite2D=body.get_node("BaseSprite");var size:int=roundi(float(f.sizes[0])*2)
	var row:Dictionary=f.rows[0];var avatar:int=int(row.get("avatar",0))
	var idle:Texture2D=Art.base_sprite(row,size,avatar);var struck:Texture2D=Art.sprite_pose(row,"attack",size,avatar) if Art.has_pose(row,"attack",avatar) else idle
	var target:Node2D=f.bodies[int(actual.target)];var target_sprite:Sprite2D=target.get_node("BaseSprite")
	var motion:String=str(body.get_meta("motion_phase","")) if body.get_meta("motion_event",-1)==_event_index else ""
	var travel:float=body.position.distance_to(f.positions[0]);_max_travel=maxf(_max_travel,travel)
	_max_ground_error=maxf(_max_ground_error,Grounded.planted_error(sprite))
	var source:Dictionary=TeamVisual.source(f.stage,sprite,row,size,"steel_slice")
	var base:Dictionary={"event":_event_index,"actor":actual.actor,"target":actual.target,"damage":actual.damage,"frame":frame,"ground_error":Grounded.planted_error(sprite),"travel":travel,"depth":body.position.y-Vector2(f.positions[0]).y,"draw_z":body.z_index,"target_z":target.z_index,"pose":"idle" if sprite.texture==idle else ("attack" if sprite.texture==struck else "unknown"),"lean":sprite.rotation,"weapon":source,"digest":Worker.digest(snap.events)}
	if not ck(sprite.texture in [idle,struck] and Grounded.planted_error(sprite)<=.05 and f.ground_contains(body.position),"actual supplied steel art and plated sole on arena floor"):return
	if motion=="anticipation":_record("windup",base)
	if motion=="strike":
		if sprite.texture==struck and source.get("kind")=="weapon_mask" and float(source.get("alpha",0))>=.44:
			_stroke_verified=true
		if actual.kind=="miss" and not source.is_empty():
			var axis:Vector2=(Vector2(f.positions[actual.target])-Vector2(f.positions[0])).normalized()
			var clearance:float=Geometry.clearance(f.stage,target_sprite,source.point,axis)
			_closest_miss_clearance=minf(_closest_miss_clearance,clearance)
			if not _baseline_observe:ck(clearance>=44.0,"actual miss stroke tip stays clear of opaque target")
		_record("strike",base)
	if motion=="recovery":_record("recovery",base)
	if is_instance_valid(f._team_visual_layer):
		for clip in f._team_visual_layer.clips:
			if int(clip.index)!=_event_index:continue
			var cue:Dictionary=clip.cue
			if not ck(cue.style=="steel_slice" and cue.actor==actual.actor and cue.target==actual.target and cue.skill==actual.skill,"actual entered stroke identity"):return
			if clip.phase!="impact":
				if not ck(cue.damage==0 and cue.absorbed==0 and not cue.crit and not cue.contact,"no unearned damage in steel windup/strike"):return
			else:
				if not ck(cue.damage==actual.damage and cue.absorbed==actual.absorbed and cue.crit==actual.crit,"exact entered steel outcome receipt"):return
				if actual.kind=="miss" and (cue.contact or cue.damage>0 or cue.absorbed>0 or clip.has("original_impact_painted")):_positive_on_miss=true
				var resolved:String="whiff" if actual.kind=="miss" else "impact"
				if not _phase_frames.has(resolved):
					_landing_verified=Geometry.impact_verified(f.stage,target_sprite,clip.anchors) and TeamVisual.melee_reaches(clip.anchors,float(clip.size))
					if not _baseline_observe and actual.kind!="miss":
						ck(_landing_verified and clip.anchors.get("source_kind")=="weapon_mask" and Vector2(clip.anchors.from).distance_to(Vector2(clip.anchors.to))<=30.0,"actual sword reaches measured opaque contact without long-range phantom hit")
						_depth_verified=body.position.y>target.position.y+15.0 and body.z_index>target.z_index
						ck(_depth_verified,"real near-floor foot position and painter depth foreground shield")
					_record(resolved,base.merged({"anchors":clip.anchors,"contact_verified":_landing_verified,"contact":cue.contact}))
	var label:String="ПРОМАХ" if actual.kind=="miss" else (("КРИТ! " if actual.crit else "")+"−%d"%actual.damage)
	var labels:int=0
	for node in f._effects:
		if is_instance_valid(node) and node is Label and node.has_meta("combat_cue_target") and int(node.get_meta("combat_cue_target"))==int(actual.target) and node.text==label:
			_actual_label=true;labels+=1
	if not _baseline_observe:ck(labels<=1,"one real basic outcome label, never duplicate steel damage")
	# The latest true direct reply must keep its own visible label even
	# with the real thorn reflection and/or life-steal in this suffix.
	for later in f.events.slice(_event_index+1):
		if not (later.get("actor")==int(actual.target) and later.get("kind") in ["attack","miss"] or later.get("actor")==0 and later.get("kind")=="reflect"):continue
		var later_label:String="ПРОМАХ" if later.kind=="miss" else (("КРИТ! " if later.crit else "")+"−%d"%later.damage)
		for node in f._effects:
			if is_instance_valid(node) and node is Label and int(node.get_meta("combat_cue_target",-1))==int(later.target) and node.text==later_label:
				if later.kind=="reflect":_reflect_seen=true
				elif not _reply_label and _actual_label:
					_reply_label=true;_record("reply",base.merged({"reply_actor":later.actor,"reply_target":later.target,"reply_damage":later.damage}))
	if not motion.is_empty():
		var button:Control=find_meta(ui.center,"skill_id","basic")
		if is_instance_valid(button) and not button.disabled and int(snap.choice.remaining_ms)==60000:_ready_during_motion=true
	var reply_index:int=int(target.get_meta("motion_event",-1))
	if reply_index>_event_index and reply_index<f.events.size() and f.events[reply_index].actor==actual.target:
		if not _actual_label:_early_reply=true
		_later_reply=true
	if _actual_label and motion.is_empty() and travel<.05 and sprite.texture==idle and body.z_index==int(Vector2(f.positions[0]).y/60.0)+1:
		_recovered=true;_record("settled",base)

func _run()->void:
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(_native and _mode==1 and _source.length()==40 and expected.is_absolute_path() and expected==OS.get_environment("XDG_DATA_HOME").simplify_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/") and DirAccess.make_dir_recursive_absolute(_out)==OK,"isolated native warrior actual Game fixture"):stop();return
	_geometry=load("res://tests/combat_visual_overlap_q03.gd")
	var seed:int=549813 if _miss_fixture else 549814
	_manifest={"source":_source,"mode":_mode,"case":"warrior-real-steel-stroke","resolution":[_size.x,_size.y],"renderer":DisplayServer.get_name(),"seed":seed,"strict":_strict,"fixture":"actual Game new Warrior, real arena reservation and manual attack"}
	Engine.max_fps=60;root.borderless=true;root.position=Vector2i.ZERO;root.size=_size
	game=root.get_node_or_null("Game")
	if not ck(is_instance_valid(game) and game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone actual Game"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://q03-warrior-stroke.save"
	if not ck(game.create_character("QA Воин",0,"warrior","QA Визуал","f2p",seed).get("ok",false) and game.npcs.size()==1000,"actual new warrior and 1000 NPCs"):stop();return
	game.set_speed(0)
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main scene entry"):stop();return
	await frames(8);ui=current_scene
	var ticket:Dictionary=await _start();var id:String=str(ticket.get("job_id",""))
	if not ck(ticket.get("ok",false) and ticket.get("pending",false) and not id.is_empty(),"actual canonical Warrior arena reservation"):stop();return
	if not await boundary(id) or not _surface(id,"idle") or not await _capture("idle"):stop();return
	var snap:Dictionary=game.manual_state();_initial_count=snap.events.size()
	var button:Control=find_meta(ui.center,"skill_id","basic")
	if not ck(int(snap.choice.actor_index)==0 and button.get_meta("skill_name")=="Удар","actual Warrior basic choice"):stop();return
	_capture_impact=true
	if not await pointer(button) or not ck(await boundary(id),"actual chosen Warrior action reaches next canonical boundary"):stop();return
	if not _surface(id,"committed") or not await _capture("committed"):stop();return
	await frames(45)
	if not ck(not FileAccess.file_exists(game.save_path),"no QA or user save written"):stop();return
	stop()

func stop()->void:
	_manifest["steel_frames"]=_phase_frames;_manifest["steel_order"]=_phase_order
	_manifest["steel_event_index"]=_event_index;_manifest["steel_damage"]=_event_damage;_manifest["ground_error"]=_max_ground_error;_manifest["body_travel"]=_max_travel
	ck(_event_index>=0 and (_event_damage==0 if _miss_fixture else _event_damage>0) and _actual_label and _max_ground_error<=.05 and _recovered,"exact real entered Warrior outcome and grounded recovery")
	if not _baseline_observe:ck(_phase_frames.has("windup") and _phase_frames.has("strike") and _phase_frames.has("recovery") and _ready_during_motion and _later_reply and not _early_reply and _stroke_verified and _reply_label and _reflect_seen and (_miss_fixture or (_landing_verified and _depth_verified and _max_travel>50.0)),"distinct actual steel preparation, strike, truthful outcome and recovery, live input")
	if not _baseline_observe and _miss_fixture:ck(not _positive_on_miss and _closest_miss_clearance>=44.0 and is_finite(_closest_miss_clearance),"actual miss has clear measured blade, zero damaging contact paint")
	_manifest["miss_clearance"]=_closest_miss_clearance if is_finite(_closest_miss_clearance) else null
	print("ROLLING_Q03_STEEL ","PASS" if failures==0 else "FAIL"," order=",_phase_order," damage=",_event_damage," contact=",_landing_verified," ready=",_ready_during_motion," later_reply=",_later_reply," early_reply=",_early_reply," ground_error=",_max_ground_error," travel=",_max_travel)
	super.stop()
