extends "res://tests/visualfix_native_capture_q06.gd"
## Real new Mage, actual isolated Game/Main arena choice and recorded attack.
## Native phase observation reads the actual rendered clip/actor; the helper
## neither adds events nor changes presentation speed or simulation time.
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
var _baseline_observe:bool=false
var _miss_fixture:bool=false
var _reply_after_contact:bool=false
var _positive_paint_on_miss:bool=false
var _phase_frames:Dictionary={}
var _phase_order:Array=[]
var _event_index:int=-1
var _event_damage:int=-1
var _max_ground_error:float=0.0
var _actual_label:bool=false
var _source_checked:bool=false
var _landing_checked:bool=false
var _paint_proofs:int=0
var _recovered:bool=false
var _last_frame:int=-1

func _initialize()->void:
	_baseline_observe="--baseline-observe" in OS.get_cmdline_user_args()
	_miss_fixture="--miss-fixture" in OS.get_cmdline_user_args()
	super._initialize()

func _record_frame(phase:String,f:TeamBattleView,record:Dictionary)->void:
	if _phase_frames.has(phase):return
	if _write_frame("orb-"+phase):
		_phase_order.append(phase)
		_phase_frames[phase]=record
		print("Q03_ORB_FRAME ",phase," ",JSON.stringify(record))

func _native_frame()->void:
	if not _capture_impact:return
	var f:TeamBattleView=_field()
	if not is_instance_valid(f):return
	var snap:Dictionary=game.manual_state()
	if f.event_ndx!=snap.get("events",[]).size() or f.events!=snap.get("events",[]) or f.events.size()<=_initial_count:return
	for i in range(_initial_count,f.events.size()):
		var ev:Dictionary=f.events[i]
		if ev.get("actor")==0 and ev.get("skill")=="Магический снаряд" and ev.get("kind") in ["attack","miss"]:
			_event_index=i;_event_damage=int(ev.damage);break
	if _event_index<0:return
	var frame:int=Engine.get_process_frames()
	if frame<=_last_frame:return
	_last_frame=frame
	var actual:Dictionary=f.events[_event_index]
	var body:Node2D=f.bodies[0];var sprite:Sprite2D=body.get_node("BaseSprite")
	_max_ground_error=maxf(_max_ground_error,Grounded.planted_error(sprite))
	if is_instance_valid(f._team_visual_layer):
		for clip in f._team_visual_layer.clips:
			if clip.get("index")!=_event_index:continue
			var phase:String=str(clip.phase);var cue:Dictionary=clip.cue
			if not ck(cue.style=="arcane_orb" and cue.actor==actual.actor and cue.target==actual.target and cue.skill==actual.skill,"actual entered mage clip identity "+phase):return
			if phase!="impact":
				if not ck(not cue.crit and cue.damage==0 and cue.absorbed==0 and not cue.contact,"no unearned damage in mage windup/flight"):return
			else:
				if not ck(cue.damage==actual.damage and cue.absorbed==actual.absorbed and cue.crit==actual.crit,"exact committed mage impact receipt"):return
			var painted:Dictionary=clip.get("rendered_arcane_orb",{})
			if not painted.is_empty():
				_paint_proofs+=1
				var expected_phase:String="charge" if phase=="anticipation" else ("flight" if phase=="windup" else "impact")
				if not ck(painted.single_core and painted.phase==expected_phase,"one actual drawn arcane core for entered phase"):return
				if phase=="windup" and not ck(Vector2(painted.center).distance_to(f._team_visual_layer._ranged_center("arcane_orb",clip.anchors.from,clip.anchors.to,float(clip.progress),float(clip.size)))<.01,"native orb tracks exact verified flight path"):return
				if phase=="impact":
					if actual.kind=="miss":_positive_paint_on_miss=true
					if not ck(painted.actual_hp_damage==actual.damage and Vector2(painted.center).distance_to(Vector2(clip.anchors.to))<.01,"one localized positive contact at verified actual landing"):return
			var common:Dictionary={"event":_event_index,"actor":actual.actor,"target":actual.target,"damage":actual.damage,"frame":frame,"phase":phase,"progress":clip.get("progress",clip.get("age",0)),"paint":painted,"ground_error":Grounded.planted_error(sprite),"digest":Worker.digest(snap.events)}
			if phase=="anticipation":
				_source_checked=true
				if float(clip.progress)>.15:_record_frame("charge",f,common)
			elif phase=="windup":
				if float(clip.anchors.get("source_alpha",0))>=.44:_source_checked=true
				if float(clip.progress)>.18:_record_frame("flight",f,common)
			elif phase=="impact":
				_landing_checked=bool(actual.kind=="miss" or int(actual.damage)+int(actual.absorbed)>0) and float(clip.anchors.get("source_alpha",0))>=.44
				_record_frame("impact",f,common)
	var label:String="ПРОМАХ" if actual.kind=="miss" else (("КРИТ! " if actual.crit else "")+"−%d"%actual.damage)
	for node in f._effects:
		if is_instance_valid(node) and node is Label and node.has_meta("combat_cue_target") and int(node.get_meta("combat_cue_target"))==int(actual.target) and node.text==label:
			_actual_label=true
	var reply:Node2D=f.bodies[int(actual.target)]
	var reply_index:int=int(reply.get_meta("motion_event",-1))
	if reply_index>_event_index and reply_index<f.events.size() and f.events[reply_index].actor==actual.target:
		if not _baseline_observe and not ck(_phase_frames.has("recovery") if _miss_fixture else _phase_frames.has("impact"),"actual later NPC reply starts after Mage presentation, not before"):return
		_reply_after_contact=true
	if body.get_meta("motion_event",-1)==_event_index and body.get_meta("motion_phase","")=="recovery":
		_record_frame("recovery",f,{"event":_event_index,"frame":frame,"ground_error":Grounded.planted_error(sprite),"distance":body.position.distance_to(f.positions[0]),"digest":Worker.digest(snap.events)})
	if _phase_frames.has("recovery") and not body.has_meta("motion_event") and body.position.distance_to(f.positions[0])<.1:
		_recovered=true

func _run()->void:
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(_native and _mode==1 and _source.length()==40 and expected.is_absolute_path() and expected==OS.get_environment("XDG_DATA_HOME").simplify_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/") and DirAccess.make_dir_recursive_absolute(_out)==OK,"isolated native mage actual Game fixture"):stop();return
	_geometry=load("res://tests/combat_visual_overlap_q03.gd")
	var seed:int=549813 if _miss_fixture else 549814
	_manifest={"source":_source,"mode":_mode,"case":"mage-arcane-orb","resolution":[_size.x,_size.y],"renderer":DisplayServer.get_name(),"seed":seed,"strict":_strict,"fixture":"actual Game new Mage, real arena reservation and manual attack"}
	Engine.max_fps=60;root.borderless=true;root.position=Vector2i.ZERO;root.size=_size
	game=root.get_node_or_null("Game")
	if not ck(is_instance_valid(game) and game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone actual Game"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://q03-mage-orb.save"
	if not ck(game.create_character("QA Маг",0,"mage","QA Визуал","f2p",seed).get("ok",false) and game.npcs.size()==1000,"actual new mage and 1000 NPCs"):stop();return
	game.set_speed(0)
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main scene entry"):stop();return
	await frames(8);ui=current_scene
	var ticket:Dictionary=await _start();var id:String=str(ticket.get("job_id",""))
	if not ck(ticket.get("ok",false) and ticket.get("pending",false) and not id.is_empty(),"actual canonical Mage arena reservation"):stop();return
	if not await boundary(id) or not _surface(id,"idle") or not await _capture("idle"):stop();return
	var snap:Dictionary=game.manual_state();_initial_count=snap.events.size()
	var button:Control=find_meta(ui.center,"skill_id","basic")
	if not ck(int(snap.choice.actor_index)==0 and button.get_meta("skill_name")=="Магический снаряд","actual Mage basic choice"):stop();return
	_capture_impact=true
	if not await pointer(button) or not ck(await boundary(id),"actual chosen Mage action reaches next canonical boundary"):stop();return
	if not _surface(id,"committed") or not await _capture("committed"):stop();return
	await frames(45)
	if not ck(not FileAccess.file_exists(game.save_path),"no QA or user save written"):stop();return
	stop()

func stop()->void:
	_manifest["orb_frames"]=_phase_frames;_manifest["orb_order"]=_phase_order
	_manifest["orb_event_index"]=_event_index;_manifest["orb_damage"]=_event_damage;_manifest["ground_error"]=_max_ground_error;_manifest["recovered"]=_recovered
	if _miss_fixture:
		ck(_event_index>=0 and _event_damage==0 and _actual_label and _source_checked and _max_ground_error<=.05 and _recovered and not _positive_paint_on_miss and _reply_after_contact,"one real canonical miss, no fake positive impact and later actual reply")
	else:
		ck(_event_index>=0 and _event_damage>0 and _actual_label and _source_checked and _landing_checked and _max_ground_error<=.05 and _recovered,"one real positive Mage event, exact native damage cue and grounded stable recovery")
		if not _baseline_observe:ck(_phase_frames.has("charge") and _phase_frames.has("flight") and _phase_frames.has("impact") and _phase_frames.has("recovery") and _phase_order.find("charge")<_phase_order.find("flight") and _phase_order.find("flight")<_phase_order.find("impact") and _paint_proofs>=3 and _reply_after_contact,"actual ordered distinct charge/flight/contact/recovery and later committed reply")
	print("ROLLING_Q03_ORB ","PASS" if failures==0 else "FAIL"," order=",_phase_order," paint_proofs=",_paint_proofs," source=",_source_checked," landing=",_landing_checked," actual_damage=",_event_damage," grounded_error=",_max_ground_error," recovered=",_recovered)
	super.stop()
