extends "res://tests/visualfix_native_capture_q06.gd"
## Actual newly created Archer, real Main/arena choice and entered event.
## Observe the approved draw/idle raster, one physical shaft and contact.
## Never fabricate a character pose, event, hit, miss or target.
const Art=preload("res://scripts/art.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const ArcherGeometry=preload("res://scripts/team_archer_release.gd")
var _baseline_observe:bool=false
var _miss_fixture:bool=false
var _phase_frames:Dictionary={}
var _phase_order:Array=[]
var _event_index:int=-1
var _event_damage:int=-1
var _ground_error:float=0.0
var _max_travel:float=0.0
var _label_seen:bool=false
var _draw_verified:bool=false
var _release_verified:bool=false
var _landing_verified:bool=false
var _recovered:bool=false
var _later_reply:bool=false
var _ready_during_flight:bool=false
var _measured_tip:bool=false
var _last_frame:int=-1
var _last_progress:float=-1.0

func _initialize()->void:
	_baseline_observe="--baseline-observe" in OS.get_cmdline_user_args()
	_miss_fixture="--miss-fixture" in OS.get_cmdline_user_args()
	super._initialize()

func _record(phase:String,record:Dictionary)->void:
	if _phase_frames.has(phase):return
	if _write_frame("archer-"+phase):
		_phase_order.append(phase);_phase_frames[phase]=record
		print("Q03_ARCHER_FRAME ",phase," ",JSON.stringify(record))

func _native_frame()->void:
	if not _capture_impact:return
	var f:TeamBattleView=_field()
	if not is_instance_valid(f):return
	var snap:Dictionary=game.manual_state()
	if f.event_ndx!=snap.get("events",[]).size() or f.events!=snap.get("events",[]) or f.events.size()<=_initial_count:return
	for i in range(_initial_count,f.events.size()):
		var ev:Dictionary=f.events[i]
		if ev.get("actor")==0 and ev.get("skill")=="Выстрел из лука" and ev.get("kind") in ["attack","miss"]:
			_event_index=i;_event_damage=int(ev.damage);break
	if _event_index<0:return
	var frame:int=Engine.get_process_frames()
	if frame<=_last_frame:return
	_last_frame=frame
	var actual:Dictionary=f.events[_event_index];var body:Node2D=f.bodies[0]
	var sprite:Sprite2D=body.get_node("BaseSprite");var size:int=roundi(float(f.sizes[0])*2)
	var row:Dictionary=f.rows[0];var avatar:int=int(row.get("avatar",0))
	var idle:Texture2D=Art.base_sprite(row,size,avatar);var drawn:Texture2D=Art.sprite_pose(row,"attack",size,avatar)
	_ground_error=maxf(_ground_error,Grounded.planted_error(sprite));_max_travel=maxf(_max_travel,body.position.distance_to(f.positions[0]))
	var arrows:Array=f._effects.filter(func(n):return is_instance_valid(n) and not n.is_queued_for_deletion() and n.visible and n.get_meta("team_archer_event",-1)==_event_index)
	var shot:Dictionary=f._archer_shots.get(0,{})
	var base:Dictionary={"event":_event_index,"actor":actual.actor,"target":actual.target,"damage":actual.damage,"frame":frame,"ground_error":Grounded.planted_error(sprite),"digest":Worker.digest(snap.events)}
	if not shot.is_empty() and shot.event==_event_index and sprite.texture==drawn:
		var origin:Dictionary=ArcherGeometry.draw_origin(f.stage,sprite,row,size)
		if not ck(arrows.is_empty() and not origin.is_empty() and float(origin.alpha)>=.44,"actual approved bow draw with no independent shaft"):return
		_draw_verified=true
		_record("draw",base.merged({"source":str(origin.point),"shaft_count":0}))
	if not arrows.is_empty():
		var arrow:Node2D=arrows[0];var a:Vector2=arrow.get_meta("team_archer_from");var b:Vector2=arrow.get_meta("team_archer_to")
		var axis:Vector2=(b-a).normalized();var u:float=(arrow.position-a).dot(axis)/maxf(1.0,a.distance_to(b))
		if not ck(arrows.size()==1 and sprite.texture==idle and arrow.get_meta("team_archer_actor")==actual.actor and arrow.get_meta("team_archer_target")==actual.target and arrow.get_meta("team_archer_release_idle") and float(arrow.get_meta("team_archer_origin_alpha"))>=.44,"exact one entered shaft, approved idle already replanted"):return
		if not ck(u>=-.01 and u<=1.01 and u>=_last_progress-.01 and arrow.position.distance_to(a.lerp(b,clampf(u,0,1)))<.05,"shaft follows one measured path, no new flight"):return
		_last_progress=u;_release_verified=true
		if actual.kind=="miss":
			var target_sprite:Sprite2D=f.bodies[int(actual.target)].get_node("BaseSprite")
			if not ck(ArcherGeometry.flight_clear(f.stage,target_sprite,arrow.position,axis) and float(arrow.get_meta("team_archer_target_alpha"))<.01,"actual whiff shaft never reaches opaque target"):return
			if not _baseline_observe and not ck(a.distance_to(b)>60.0,"actual clear whiff travels beyond the bow while preserving full opaque clearance"):return
		else:
			if not ck(float(arrow.get_meta("team_archer_target_alpha"))>=.44,"actual hit path ends at measured opaque target"):return
		if arrow.has_meta("measured_arrow_tip"):
			var tip:Polygon2D=arrow.get_node_or_null("ArrowTip") as Polygon2D
			if not ck(is_instance_valid(tip) and float(tip.polygon[0].x)==0.0 and Array(tip.polygon).all(func(p):return p.x<=0.0),"actual physical tip ends precisely at measured origin/contact"):return
			_measured_tip=true
		var info:Dictionary=base.merged({"position":str(arrow.position),"progress":u,"shaft_count":1,"idle_pose":true})
		_record("release",info)
		if _phase_frames.has("release") and frame>int(_phase_frames.release.frame) and u>.25:_record("flight",info)
		var button:Control=find_meta(ui.center,"skill_id","basic")
		if is_instance_valid(button) and not button.disabled and int(snap.choice.remaining_ms)==60000:_ready_during_flight=true
	if is_instance_valid(f._team_visual_layer):
		for clip in f._team_visual_layer.clips:
			if int(clip.index)!=_event_index or clip.phase!="impact":continue
			var cue:Dictionary=clip.cue;var target_sprite:Sprite2D=f.bodies[int(actual.target)].get_node("BaseSprite")
			if not ck(cue.damage==actual.damage and cue.absorbed==actual.absorbed and cue.crit==actual.crit and cue.actor==actual.actor and cue.target==actual.target,"exact committed hit or miss cue"):return
			if actual.kind=="miss" and not ck(cue.damage==0 and not cue.contact,"real whiff has no damaging contact cue"):return
			# Check the actual first drawn resolved contact; its harmless
			# fading aftermath remains at that real historical point after
			# the later genuine opponent response moves the target away.
			var resolved:String="whiff" if actual.kind=="miss" else "impact"
			if not _phase_frames.has(resolved):
				_landing_verified=ArcherGeometry.impact_verified(f.stage,target_sprite,clip.anchors)
				if not ck(_landing_verified,"actual first resolved contact or clear whiff at recorded endpoint"):return
				_record(resolved,base.merged({"landing":str(clip.anchors.to),"contact":cue.contact}))
	var label:String="ПРОМАХ" if actual.kind=="miss" else (("КРИТ! " if actual.crit else "")+"−%d"%actual.damage)
	for node in f._effects:
		if is_instance_valid(node) and node is Label and node.has_meta("combat_cue_target") and int(node.get_meta("combat_cue_target"))==int(actual.target) and node.text==label:_label_seen=true
	if _label_seen and _release_verified and shot.is_empty() and sprite.texture==idle and arrows.is_empty():
		_recovered=true
		var previous:int=int(_phase_frames.get("impact",_phase_frames.get("whiff",{})).get("frame",-1))
		if frame>previous:_record("settled",base.merged({"shaft_count":0,"idle_pose":true}))
	var reply:Node2D=f.bodies[int(actual.target)];var reply_id:int=int(reply.get_meta("motion_event",-1))
	if reply_id>_event_index and reply_id<f.events.size() and f.events[reply_id].actor==actual.target:
		if not _baseline_observe and not ck(_label_seen and _release_verified,"later actual reply starts after entered arrow outcome"):return
		_later_reply=true

func _run()->void:
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(_native and _mode==1 and _source.length()==40 and expected.is_absolute_path() and expected==OS.get_environment("XDG_DATA_HOME").simplify_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/") and DirAccess.make_dir_recursive_absolute(_out)==OK,"isolated native Archer actual Game fixture"):stop();return
	_geometry=load("res://tests/combat_visual_overlap_q03.gd")
	var seed:int=549813 if _miss_fixture else 549814
	_manifest={"source":_source,"mode":_mode,"case":"archer-real-release","resolution":[_size.x,_size.y],"renderer":DisplayServer.get_name(),"seed":seed,"strict":_strict,"fixture":"actual Game new Archer, real arena reservation and manual attack"}
	Engine.max_fps=60;root.borderless=true;root.position=Vector2i.ZERO;root.size=_size
	game=root.get_node_or_null("Game")
	if not ck(is_instance_valid(game) and game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone actual Game"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://q03-archer-release.save"
	if not ck(game.create_character("QA Лучник",0,"archer","QA Визуал","f2p",seed).get("ok",false) and game.npcs.size()==1000,"actual new Archer and 1000 NPCs"):stop();return
	game.set_speed(0)
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main scene entry"):stop();return
	await frames(8);ui=current_scene
	var ticket:Dictionary=await _start();var id:String=str(ticket.get("job_id",""))
	if not ck(ticket.get("ok",false) and ticket.get("pending",false) and not id.is_empty(),"actual canonical Archer arena reservation"):stop();return
	if not await boundary(id) or not _surface(id,"idle") or not await _capture("idle"):stop();return
	var snap:Dictionary=game.manual_state();_initial_count=snap.events.size()
	var button:Control=find_meta(ui.center,"skill_id","basic")
	if not ck(int(snap.choice.actor_index)==0 and button.get_meta("skill_name")=="Выстрел из лука","actual Archer basic choice"):stop();return
	_capture_impact=true
	if not await pointer(button) or not ck(await boundary(id),"actual chosen Archer action reaches next canonical boundary"):stop();return
	if not _surface(id,"committed") or not await _capture("committed"):stop();return
	await frames(45)
	if not ck(not FileAccess.file_exists(game.save_path),"no QA or user save written"):stop();return
	stop()

func stop()->void:
	_manifest["arrow_frames"]=_phase_frames;_manifest["arrow_order"]=_phase_order;_manifest["arrow_event_index"]=_event_index;_manifest["arrow_damage"]=_event_damage;_manifest["ground_error"]=_ground_error;_manifest["body_travel"]=_max_travel
	ck(_event_index>=0 and (_event_damage==0 if _miss_fixture else _event_damage>0) and _label_seen and _ground_error<=.05 and _max_travel<=.05,"exact real HP receipt and planted stationary archer")
	if not _baseline_observe:ck(_draw_verified and _release_verified and _landing_verified and _recovered and _measured_tip and _ready_during_flight and _later_reply and _phase_frames.has("draw") and _phase_frames.has("release") and _phase_frames.has("flight") and _phase_frames.has("whiff" if _miss_fixture else "impact") and _phase_frames.has("settled"),"distinct native draw→single flight→hit/miss→settle, input remains live")
	print("ROLLING_Q03_ARCHER ","PASS" if failures==0 else "FAIL"," order=",_phase_order," damage=",_event_damage," draw=",_draw_verified," release=",_release_verified," landing=",_landing_verified," measured=",_measured_tip," ready=",_ready_during_flight," reply=",_later_reply," ground_error=",_ground_error," travel=",_max_travel)
	super.stop()
