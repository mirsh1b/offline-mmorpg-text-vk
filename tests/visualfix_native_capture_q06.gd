extends "res://tests/beta9_manual_choice_c02_qa.gd"
## Artifact-only, deterministic isolated MAIN journey. Production Game, scheduler,
## Combat and UI signals are real; fixture level/schedule/roster setup is explicit.
const Arena=preload("res://scripts/team_arena.gd")
const Economy=preload("res://scripts/economy.gd")
var _source:String=""
var _out:String=""
var _mode:int=1
var _pve:bool=false
var _size:=Vector2i(1920,1080)
var _native:bool=true
var _strict:bool=false
var _geometry:Script
var _originals:Array=[]
var _manifest:Dictionary={}
var _initial_count:int=0
var _impact_written:bool=false
var _impact_samples:Array=[]
var _impact_failure_saved:bool=false
var _capture_impact:bool=false

func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--source-sha="):_source=arg.trim_prefix("--source-sha=")
		if arg.begins_with("--out="):_out=arg.trim_prefix("--out=")
		if arg.begins_with("--mode="):_mode=int(arg.trim_prefix("--mode="))
		if arg=="--size=1600x900":_size=Vector2i(1600,900)
		if arg=="--headless-structure":_native=false
		if arg=="--strict":_strict=true
		if arg=="--pve":_pve=true
	if _native:RenderingServer.frame_post_draw.connect(_native_frame)
	super._initialize()

func _ready_actor(a:Dictionary)->void:
	var now:float=float(game.time_min)
	var level:int=20 if _mode==30 else 10
	a["level"]=level;a["online"]=true;a["energy"]=100.0;a["energy_time"]=now
	game.activity_data["physiology"].erase(a["id"])
	S.transition_presence(game,str(a["id"]),true)
	if a["id"]=="player":return
	a["break_until"]=0.0;a["fatigue"]=0.0;a["session_start"]=now;a["session_end"]=now+180.0;a["last_online_update"]=now
	a["time_profile"]={"version":1,"free_time":1.0,"flexibility":1.0,"work_kind":"none","work_start_min":0,"work_duration_min":0,"work_week_mask":0,"sleep_minutes":420}
	a["schedule"]["windows"]=[{"start":0.0,"duration":1440.0}]
	a["schedule"]["week_mask"]=127;a["schedule"]["week_version"]=2;a["schedule"]["active_days"]=7
	a["base_schedule"]=a["schedule"].duplicate(true)

func _team_id(size:int,id:String)->String:return str(game.team_arena_data["membership"][str(size)].get(id,""))
func _arena_fixture(size:int)->Dictionary:
	_ready_actor(game.player)
	for i in size*2-1:_ready_actor(game.npcs[i])
	if not await social(game.team_arena_create(size,"Рубеж · QA Левый")):return {}
	var left_id:=_team_id(size,"player")
	for i in range(size-1):
		if not await social(game.team_arena_recruit(size,str(game.npcs[i]["id"]))):return {}
	var chief:Dictionary=game.npcs[size*2-2]
	if not await social(Arena.create(game,chief,size,"Рубеж · QA Правый")):return {}
	var right_id:=_team_id(size,str(chief["id"]))
	for i in range(size-1,size*2-2):
		if not await social(Arena.recruit(game,chief,size,str(game.npcs[i]["id"]))):return {}
	var l:Dictionary=game.team_arena_data["teams"][str(size)][left_id]
	var r:Dictionary=game.team_arena_data["teams"][str(size)][right_id]
	if not ck(l.members.size()==size and r.members.size()==size,"actual full canonical memberships"):return {}
	if size==5:
		var hour:int=floori(fposmod(float(game.calendar_minutes()),1440.0)/60.0)
		if not await social(game.team_arena_schedule(size,hour,(hour+2)%24)):return {}
		for id in l.members:
			if id!="player" and not await social(Arena.schedule(game,game.get_actor(id),size,hour,(hour+2)%24)):return {}
		for id in r.members:
			if not await social(Arena.schedule(game,game.get_actor(id),size,hour,(hour+2)%24)):return {}
		if not ck(l.schedule.approved and r.schedule.approved,"actual independently consented team windows"):return {}
	for id in l.members+r.members:_ready_actor(game.get_actor(id))
	if size==5:game.player.level=30 # fixture survival through next real team decision
	return game.team_arena_match(size,right_id,true,false)

func _mass_fixture()->Dictionary:
	var chief:Dictionary={}
	for a in game.npcs:
		if str(a.get("guild_id","" )).is_empty():chief=a;break
	if not ck(not chief.is_empty(),"actual unaligned enemy chief"):return {}
	for a in [game.player,chief]:
		_ready_actor(a);a.gold=maxi(250,int(a.gold))
	if not await social(game.guild_create("Стражи QA",true)) or not await social(Guild.create(game,chief,"Легион QA",true)):return {}
	var l:Dictionary=Guild.guild_of(game,game.player);var r:Dictionary=Guild.guild_of(game,chief)
	# Explicit fixture-only endgame access. Guild._join is the production
	# membership operation; no generated substitutes or mocked participants.
	for g in [l,r]:
		g.level=9;g.recruit_target=30;g.open=true;g.min_level=1;g.strategy="balanced"
		for a in game.npcs:
			if g.members.size()==30:break
			if str(a.get("guild_id","" )).is_empty():Guild._join(game,a,g)
		if not ck(g.members.size()==30,"30 distinct actual guild members "+str(g.id)):return {}
		for a in Guild.members(game,str(g.id)):_ready_actor(a)
		g.next_mass_war_at=float(game.time_min)
	game.player.level=100 # fixture survival through a second decision only
	return game.guild_mass_war(str(r.id),l.members.duplicate(),true)

func _start()->Dictionary:
	if _pve:
		if not await pointer(ui.nav_buttons.get("dungeon")) or not await pointer(ui.header_labels.get("manual_toggle")) or not await pointer(find_meta(ui.center,"timed_action","player_dungeon")):return {}
		return {"ok":true,"pending":true,"job_id":active_id()}
	if _mode==30:return await _mass_fixture()
	if _mode in [2,5]:return await _arena_fixture(_mode)
	_ready_actor(game.player)
	var enemies:Array=game.arena_opponents()
	if not ck(not enemies.is_empty(),"actual arena roster has eligible opponent"):return {}
	var enemy:Dictionary=enemies[0]
	_ready_actor(enemy)
	return game.player_arena(str(enemy.id),true)

func _field()->TeamBattleView:
	if not is_instance_valid(ui) or ui.current_tab!="manual" or not is_instance_valid(ui.manual_ui.visual):return null
	return ui.manual_ui.visual.team_view

func _surface(id:String,phase:String)->bool:
	var snap:Dictionary=game.manual_state();var job:Dictionary=S.job(game,id)
	var m=ui.manual_ui;var f:TeamBattleView=_field()
	if not ck(job.get("status")=="manual_wait" and snap.get("units",[]).size()==2*_mode and is_instance_valid(f),"actual Main manual "+phase+" "+str(_mode)):return false
	var ids:Dictionary={}
	for row in snap.units:ids[str(row.id)]=true
	if not ck(ids.size()==2*_mode and f.rows.size()==2*_mode and f.events==snap.events and f.event_ndx==snap.events.size(),"all distinct indexed canonical rows and exact rendered committed prefix"):return false
	var legal:Dictionary=exact_choices(snap)
	if not ck(legal.has(m.selected_target) and m.legal_targets==legal and Array(f._valid_targets)==legal.keys() and f.target_index==m.selected_target,"exact common legal union and field selection"):return false
	if not ck(int(job.deadline_ms)-S.now_ms(game)==60000 and int(snap.choice.remaining_ms)==60000,"actual canonical full 60-second step timer"):return false
	for row in snap.units:
		var view_row:Dictionary=f.rows[int(row.index)]
		if not ck(str(view_row.id)==str(row.id) and int(view_row.hp)==int(row.hp) and int(view_row.max_hp)==int(row.max_hp),"actual visible actor id and health "+str(row.index)):return false
	for skill in snap.choice.skills:
		var button:Control=find_meta(ui.center,"skill_id",skill.id)
		if not ck(is_instance_valid(button) and button.disabled==not m.selected_target in skill.target_indices,"canonical skill/target legality "+str(skill.id)):return false
		if _strict:ck(root.get_visible_rect().encloses(button.get_global_rect()) and ui.center_scroll.get_global_rect().encloses(button.get_global_rect()),"action control visible without scroll "+str(skill.id))
	var plate:Dictionary=f.mass_nameplate_fields(m.selected_target) if f.mass_mode else f.small_nameplate_fields(m.selected_target)
	var tgt:Dictionary=f.rows[m.selected_target]
	if not ck(plate.get("nick")==tgt.nick and str(plate.get("hp","")).contains("%s/%s"%[tgt.hp,tgt.max_hp]),"actual nickname/HP plate bound to current selected target"):return false
	var geometry:Dictionary={}
	if _geometry!=null and not _native:
		geometry=_geometry.inspect(f,"%dx%d-%dv%d-%s"%[_size.x,_size.y,_mode,_mode,phase],_strict,false)
		if _strict:ck(geometry.get("ok",false),"independent q03 alpha and geometry checks")
	var field_size:Vector2=f.arena_dimensions()*f.stage.scale
	var committed:Array=[]
	for event in snap.events.slice(maxi(0,_initial_count)):
		if int(event.get("actor",-1))==int(snap.choice.actor_index):committed.append({"kind":event.get("kind"),"actor":event.get("actor"),"target":event.get("target"),"skill":event.get("skill"),"damage":event.get("damage"),"round":event.get("round"),"text":event.get("text")})
	var details:Dictionary={"kind":snap.context.kind,"unit_count":snap.units.size(),"event_count":snap.events.size(),"actual_own_events":committed,"rows_digest":Worker.digest(snap.units),"events_digest":Worker.digest(snap.events),"target":m.selected_target,"target_id":tgt.id,"target_hp":[tgt.hp,tgt.max_hp],"legal":legal,"remaining_ms":snap.choice.remaining_ms,"field_width":field_size.x,"field_height":field_size.y,"geometry":geometry}
	_manifest[phase]=details
	print("VISUALFIX_FRAME ",phase," ",JSON.stringify(details))
	return true

func _case_name()->String:return "dungeon" if _pve else "%dv%d"%[_mode,_mode]

func _write_frame(phase:String)->bool:
	if not _native:return true
	var img:Image=root.get_texture().get_image()
	if img==null or img.is_empty() or img.get_size()!=_size or DisplayServer.window_get_size()!=_size:return false
	var filename:String="%s-%dx%d-%s.png"%[_case_name(),_size.x,_size.y,phase]
	if img.save_png(_out.path_join(filename))!=OK:return false
	_originals.append(filename)
	print("VISUALFIX_RAW ",filename," ",img.get_size()," source=",_source)
	return true

func _native_frame()->void:
	if not _capture_impact or _impact_samples.size()>=(10 if _mode==1 else 1):return
	var f:TeamBattleView=_field()
	if not is_instance_valid(f) or f.events.size()<=_initial_count:return
	var snap:Dictionary=game.manual_state()
	if f.events!=snap.get("events",[]) or f.event_ndx!=f.events.size():return
	# Actual effect node or actual ability clip, not an injected visual cue.
	var effect:bool=not f._effects.is_empty()
	if is_instance_valid(f._ability_layer):
		for clip in f._ability_layer.clips:
			if clip.get("phase")!="windup":effect=true;break
	if not effect:return
	var frame:int=Engine.get_process_frames()
	if not _impact_samples.is_empty() and frame<=int(_impact_samples.back().process_frame):return
	var idx:int=_impact_samples.size()+1
	var sample:Dictionary={"event_count":f.events.size(),"events_digest":Worker.digest(snap.events),"selected_target":f.target_index,"process_frame":frame,"geometry":{}}
	if _geometry!=null:
		sample.geometry=_geometry.inspect(f,"%s-%dx%d-impact-%02d"%[_case_name(),_size.x,_size.y,idx],_strict,_native and _strict)
		if _strict:ck(sample.geometry.get("ok",false),"independent actual action frame %02d"%idx)
		if not sample.geometry.get("ok",false) and not _impact_failure_saved:
			_impact_failure_saved=_write_frame("impact-failure-%02d"%idx)
	_impact_samples.append(sample)
	if not _impact_written:
		_impact_written=_write_frame("impact")
		if _impact_written:_manifest["impact"]=sample

func _capture(phase:String)->bool:
	if not _native:return true
	await RenderingServer.frame_post_draw
	var f:TeamBattleView=_field()
	if _geometry!=null and is_instance_valid(f):
		var geom:Dictionary=_geometry.inspect(f,"%s-%dx%d-%s"%[_case_name(),_size.x,_size.y,phase],_strict,_strict)
		_manifest[phase]["geometry"]=geom
		if _strict:ck(geom.get("ok",false),"independent q03 alpha and geometry at exact native "+phase+" frame")
	return ck(_write_frame(phase),"original native viewport "+phase)

func _click_field(f:TeamBattleView,target:int)->bool:
	var local:Vector2=f.mass_nameplate_rect(target).get_center() if f.mass_mode else f.small_nameplate_rect(target).get_center()
	var at:Vector2=f.stage.get_global_transform()*local
	if not ck(root.get_visible_rect().has_point(at),"actual target plate pointer inside viewport "+str(target)):return false
	var fired:Array=[]
	var observer:Callable=func(idx:int):fired.append(idx)
	f.target_selected.connect(observer)
	var motion:=InputEventMouseMotion.new();motion.position=at;motion.global_position=at;root.push_input(motion,true)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=at;ev.global_position=at;root.push_input(ev,true);await process_frame
	await frames(2)
	if is_instance_valid(f):f.target_selected.disconnect(observer)
	return ck(fired==[target],"exact actual field pointer target "+str(target)+" emitted "+str(fired))

func _run()->void:
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/"),"explicit isolated QA data namespace"):stop();return
	if not ck(_source.length()==40 and _mode in [1,2,5,30] and _out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(_out)==OK and (not _native or DisplayServer.get_name()!="headless"),"pinned source and mode, real renderer and output"):stop();return
	if ResourceLoader.exists("res://tests/combat_visual_overlap_q03.gd"):_geometry=load("res://tests/combat_visual_overlap_q03.gd")
	if _strict and not ck(_geometry!=null,"independent candidate geometry QA available"):stop();return
	_manifest={"source":_source,"mode":_mode,"case":_case_name(),"resolution":[_size.x,_size.y],"renderer":DisplayServer.get_name(),"seed":928137 if _pve else 549813,"strict":_strict,"fixture":"isolated actual Game with explicit levels/schedules and canonical combat jobs; no user save"}
	Engine.max_fps=60;root.borderless=true;root.position=Vector2i.ZERO;root.size=_size
	game=root.get_node_or_null("Game")
	if not ck(is_instance_valid(game) and game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone Game, no existing save"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://visualfix-native.save"
	var cls:String="assassin" if _pve else ("archer" if _mode==1 else "warrior")
	if not ck(game.create_character("QA Combat" if _pve else "QA Рубеж",0,cls,"QA Combat World" if _pve else "QA Визуал", "f2p",928137 if _pve else 549813).get("ok",false) and game.npcs.size()==1000,"actual new seeded world"):stop();return
	game.set_speed(0)
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main scene entry"):stop();return
	await frames(8);ui=current_scene
	if not ck(is_instance_valid(ui) and is_instance_valid(ui.center) and root.size==_size,"actual Main and requested window"):stop();return
	var ticket:Dictionary=await _start()
	var id:String=str(ticket.get("job_id",""))
	if not ck(ticket.get("ok",false) and ticket.get("pending",false) and not id.is_empty(),"real canonical manual reservation "+str(ticket.get("error",""))):stop();return
	if not await boundary(id) or not _surface(id,"idle") or not await _capture("idle"):stop();return
	var snap:Dictionary=game.manual_state();_initial_count=snap.events.size()
	var chosen:int=int(snap.choice.recommended_target)
	var skill:String=str(snap.choice.recommended_skill)
	if _strict:
		var f:TeamBattleView=_field()
		var geometry_target:int=chosen
		for idx in exact_choices(snap).keys():
			if idx!=chosen:geometry_target=int(idx);break
		var before_digest:String=Worker.digest(S.job(game,id).session)
		if not await _click_field(f,geometry_target) or not ck(ui.manual_ui.selected_target==geometry_target and Worker.digest(S.job(game,id).session)==before_digest,"actual field selection exact index does not mutate canonical session"):stop();return
		if geometry_target!=chosen and not await _click_field(f,chosen):stop();return
		if not ck(ui.manual_ui.selected_target==chosen and Worker.digest(S.job(game,id).session)==before_digest,"restore recommended target via actual field click with identical canonical digest"):stop();return
	if ui.manual_ui.selected_target!=chosen:
		var target:Control=find_meta(ui.center,"target_index",chosen)
		if not is_instance_valid(target):target=find_meta(ui.center,"manual_recommended_target",chosen)
		if not await pointer(target):stop();return
	if not ck(ui.manual_ui.selected_target==chosen,"actual recommended legal target selected by real UI"):stop();return
	_capture_impact=true
	if not await pointer(find_meta(ui.center,"skill_id",skill)):stop();return
	if not ck(await boundary(id),"actual committed GUI action reaches next boundary"):stop();return
	if not ck(not S.job(game,id).is_empty() and game.manual_state().get("events",[]).size()>_initial_count,"actual additional committed event, not speculative preview"):stop();return
	if not _surface(id,"committed") or not await _capture("committed"):stop();return
	# Give real effect clips time to draw; no domain time advances here.
	if _native and _impact_samples.size()<(10 if _mode==1 else 1):await frames(40)
	_manifest["impact_written"]=_impact_written;_manifest["impact_samples"]=_impact_samples
	if _native and _strict:
		ck(_impact_written,"required real action impact original + strict independent same-frame geometry")
		ck(_impact_samples.size()>=(6 if _mode==1 else 1),"at least six actual duel effect-bearing frame_post_draw samples; actual team impact verified")
	ck(not FileAccess.file_exists(game.save_path),"no QA or user save written")
	stop()

func stop()->void:
	if is_instance_valid(game):game.save_enabled=false
	if _native:ck(_originals.size()>=2 and _originals.has("%s-%dx%d-idle.png"%[_case_name(),_size.x,_size.y]) and _originals.has("%s-%dx%d-committed.png"%[_case_name(),_size.x,_size.y]),"two required original native checkpoints")
	_manifest["originals"]=_originals;_manifest["checks"]=checks;_manifest["failures"]=failures
	if _out.is_absolute_path():
		var file:=FileAccess.open(_out.path_join("manifest.json"),FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(_manifest,"  "));file.close()
	print("VISUALFIX_MAIN ","PASS" if failures==0 else "FAIL"," format=",_mode," size=",_size," source=",_source," checks=",checks," failures=",failures," images=",_originals.size()," clicks=",clicks)
	quit(0 if failures==0 else 1)
