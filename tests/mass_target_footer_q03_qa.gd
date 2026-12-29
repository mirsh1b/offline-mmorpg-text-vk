extends "res://tests/visualfix_native_capture_q06.gd"
## Actual 60 member Game guild reservation, real selection/hover/zoom input.
## All target/role/status fields checked against the canonical pending snapshot
## and actual world metadata. No changes to actors or events beyond fixture.
const Stat=preload("res://scripts/battle_stats_presenter.gd")
var _selection_proofs:int=0
var _rear_proof:bool=false
var _meter_proof:bool=false
var _mage_case:bool=false
var _motion_samples:Array[Dictionary]=[]
var _hover_proof:bool=false
var _zoom_proof:bool=false

func _initialize()->void:
	_mage_case="--mage-rear" in OS.get_cmdline_user_args()
	super._initialize()

func _run()->void:
	if not _mage_case:
		await super._run();return
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(_native and _mode==30 and _source.length()==40 and expected.is_absolute_path() and expected==OS.get_environment("XDG_DATA_HOME").simplify_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/") and DirAccess.make_dir_recursive_absolute(_out)==OK,"isolated native mage rear fixture"):stop();return
	_geometry=load("res://tests/combat_visual_overlap_q03.gd")
	_manifest={"source":_source,"mode":_mode,"case":"mage-rear-30v30","resolution":[_size.x,_size.y],"renderer":DisplayServer.get_name(),"seed":549813,"strict":_strict,"fixture":"actual Game new mage and real guild reservation"}
	Engine.max_fps=60;root.borderless=true;root.position=Vector2i.ZERO;root.size=_size
	game=root.get_node_or_null("Game")
	if not ck(is_instance_valid(game) and game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone actual Game"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://q03-mage-rear.save"
	if not ck(game.create_character("QA Маг",0,"mage","QA Визуал","f2p",549813).get("ok",false) and game.npcs.size()==1000,"actual created mage and 1000 NPCs"):stop();return
	game.set_speed(0)
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main scene entry"):stop();return
	await frames(8);ui=current_scene
	var ticket:Dictionary=await _mass_fixture();var id:String=str(ticket.get("job_id",""))
	if not ck(ticket.get("ok",false) and ticket.get("pending",false) and not id.is_empty(),"actual canonical mass mage reservation"):stop();return
	if not await boundary(id) or not _surface(id,"idle") or not await _capture("idle"):stop();return
	var snap:Dictionary=game.manual_state();_initial_count=snap.events.size()
	var chosen:int=int(snap.choice.recommended_target)
	var skill:String=str(snap.choice.recommended_skill)
	if ui.manual_ui.selected_target!=chosen and not await _click_field(_field(),chosen):stop();return
	_capture_impact=true
	if not await pointer(find_meta(ui.center,"skill_id",skill)) or not ck(await boundary(id),"actual legal mage action reaches next boundary"):stop();return
	if not _surface(id,"committed") or not await _capture("committed"):stop();return
	if not ck(game.manual_state().events.size()>_initial_count and not FileAccess.file_exists(game.save_path),"actual committed mage event and isolated no save"):stop();return
	if _motion_samples.size()<10:await frames(40)
	stop()

# The previous released source drew two stale nameplate frames on this
# genuine mage-fight suffix. Inspect ten distinct actual rendered frames,
# not only the eventual resting state or a computed proposed placement.
func _native_frame()->void:
	super._native_frame()
	if not _mage_case or not _capture_impact or _motion_samples.size()>=10:return
	var f:TeamBattleView=_field()
	if not is_instance_valid(f) or f.events.size()<=_initial_count:return
	var snap:Dictionary=game.manual_state()
	if f.events!=snap.get("events",[]) or f.event_ndx!=f.events.size():return
	if f._effects.is_empty() and not is_instance_valid(f._ability_layer):return
	var frame:int=Engine.get_process_frames()
	if not _motion_samples.is_empty() and frame<=int(_motion_samples.back().frame):return
	var geometry:Dictionary=_geometry.inspect(f,"mass-mage-motion-%02d"%(_motion_samples.size()+1),true,true)
	_motion_samples.append({"frame":frame,"events_digest":Worker.digest(snap.events),"max_overlap_area":geometry.max_overlap_area,"ok":geometry.ok,"plate_count":geometry.plate_count})
	ck(geometry.ok and geometry.plate_count==60,"actual native mass motion frame %02d retains all 60 clear plates"%_motion_samples.size())

func _check_context(label:String,hover:int=-1)->bool:
	await RenderingServer.frame_post_draw
	var f:TeamBattleView=_field()
	var snap:Dictionary=game.manual_state()
	var selected:int=ui.manual_ui.selected_target
	var actual:Dictionary={}
	for row in snap.units:
		if int(row.index)==selected:actual=row;break
	var display:Dictionary=f._mass_hud.get_meta("rendered_mass_target",{})
	if not ck(not actual.is_empty() and display.get("index")==selected and display.get("id")==actual.id and display.get("nick")==actual.nick and display.get("hp")=="%s/%s"%[actual.hp,actual.max_hp] and display.get("shield")==str(actual.get("shield","—")),"actual drawn selected actor/HP/shield "+label):return false
	var meta:Dictionary=f.actor_presentation(selected)
	var roles:PackedStringArray=[]
	if meta.has("vip"):roles.append("VIP %d"%meta.vip)
	if meta.has("guild_rank"):roles.append(meta.guild_rank)
	if meta.has("league"):roles.append(meta.league)
	if not ck(display.roles==roles and display.text.begins_with("ЦЕЛЬ: ") and ("HP "+display.hp) in display.text and ("Щит "+display.shield) in display.text and roles.size()==Array(roles).filter(func(r):return r in display.text).size() and f._mass_hud.font.get_string_size(display.text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x<=906.0,"actual rank/VIP tags and status fit existing footer "+label):return false
	var overlay:Node=f.stage.get_node_or_null("MassNameplateOverlay")
	var marks:Dictionary=overlay.get_meta("rendered_manual_mass_marks",{}) if is_instance_valid(overlay) else {}
	if f.mass_label_visible(f.mass_nameplate_rect(selected)):
		if not ck(marks.get(selected,{}).get("role")=="target" and marks[selected].color==Color("f6cf83"),"actual gold selected nameplate "+label):return false
	if f.mass_label_visible(f.mass_nameplate_rect(f.active_index)):
		if not ck(marks.get(f.active_index,{}).get("role")=="actor" and marks[f.active_index].color==Color("69bfc4"),"actual cyan acting nameplate distinct from target "+label):return false
	if hover>=0:
		var inspect:Dictionary=f._mass_hud.get_meta("rendered_mass_inspection",{})
		var r:Dictionary=f.rows[hover]
		if not ck(inspect.get("index")==hover and inspect.get("id")==r.id and inspect.get("nick")==r.nick and ("HP %s/%s"%[r.hp,r.max_hp]) in inspect.text and f._mass_hud.font.get_string_size(inspect.text,HORIZONTAL_ALIGNMENT_LEFT,-1,10).x<=906.0,"separate actual hover inspection text; selection retained "+label):return false
		if hover!=f.active_index and hover!=selected and f.mass_label_visible(f.mass_nameplate_rect(hover)):
			if not ck(marks.get(hover,{}).get("role")=="hover" and marks[hover].color==Color("e6e0d0"),"actual distinct neutral hover marker "+label):return false
	if not ck(f._mass_hud.get_meta("rendered_fixed_hud_rects",[]).size()==4,"no new/old hover overlay on battle field "+label):return false
	_selection_proofs+=1
	return true

func _move_to(f:TeamBattleView,index:int)->void:
	var at:Vector2=f.stage.get_global_transform()*f.mass_nameplate_rect(index).get_center()
	var move:=InputEventMouseMotion.new();move.position=at;move.global_position=at;root.push_input(move,true)
	await frames(2)

func _zoom_input(f:TeamBattleView,index:int,button:MouseButton)->void:
	var at:Vector2=f.stage.get_global_transform()*f.mass_nameplate_rect(index).get_center()
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=button;ev.pressed=down;ev.position=at;ev.global_position=at;root.push_input(ev,true)
		await process_frame
	await frames(3)

func _check_meter(f:TeamBattleView)->bool:
	var active_target:int=f.target_index
	var meter:Control=ui.manual_ui.battle_meter
	if not await pointer(find_meta(meter,"manual_meter_team",1)):return false
	var chosen:int=-1
	for candidate in meter._manual_rows:
		var row_btn:Control=find_meta(meter,"manual_meter_select_actor",int(candidate))
		if is_instance_valid(row_btn) and meter._manual_scroll.get_global_rect().encloses(row_btn.get_global_rect()):chosen=int(candidate);break
	if not ck(chosen>=0,"actual visible enemy; independent meter inspection") or not await pointer(find_meta(meter,"manual_meter_select_actor",chosen)):return false
	var detail:Control=find_meta(meter,"manual_meter_detail_actor")
	var data:Dictionary=meter.meter_snapshot()
	var hp_damage:int=int(f.rows[chosen].report.damage)
	var expected:Variant=float(hp_damage)*1000.0/int(data.canonical_elapsed_ms) if int(data.canonical_elapsed_ms)>0 else null
	var dps:Control=find_meta(find_meta(meter,"manual_meter_detail"),"manual_meter_metric","dps")
	if not ck(detail.get_meta("manual_meter_selected_index")==chosen and dps.get_meta("manual_meter_value")==Stat.formatted(expected,"dps") and f.target_index==active_target,"actual detailed enemy DPS and independent identity"):return false
	if not await pointer(find_button(meter,"Развернуть")):return false
	if not ck(meter._extra_grid.is_visible_in_tree() and f.target_index==active_target,"actual expanded meter details discoverable"):return false
	if not await pointer(find_button(meter,"Компактно")) or not await pointer(find_meta(meter,"manual_meter_team",0)):return false
	_meter_proof=true
	return true

func _rear_check(f:TeamBattleView,selected:int)->bool:
	var rear:int=-1
	for row in game.manual_state().units:
		if row.side==1 and int(row.formation_row)==2 and int(row.hp)>0 and int(row.index)!=selected:
			if (_mage_case and row.index in f._valid_targets) or (not _mage_case and row.index not in f._valid_targets):rear=int(row.index);break
	if not ck(rear>=0,"actual living canonical rear actor"):return false
	if _mage_case:
		if not await _click_field(f,rear) or not await _check_context("legal-mage-rear"):return false
	else:
		await _move_to(f,rear)
		if not await _check_context("protected-rear",rear):return false
		var data:Dictionary=f._mass_hud.get_meta("rendered_mass_inspection",{})
		if not ck(data.protected and "Защищён" in data.text,"actual distant protected rear status"):return false
		var at:Vector2=f.stage.get_global_transform()*f.mass_nameplate_rect(rear).get_center()
		var fired:Array=[];var observer:Callable=func(idx:int):fired.append(idx)
		f.target_selected.connect(observer)
		for down in [true,false]:
			var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=at;ev.global_position=at;root.push_input(ev,true);await process_frame
		await frames(2);f.target_selected.disconnect(observer)
		if not ck(fired.is_empty() and f.target_index==selected,"protected rear click refused without changing selected actor"):return false
	_rear_proof=true
	return true

func _capture(phase:String)->bool:
	if not await _check_context(phase):return false
	if not await super._capture(phase):return false
	if phase!="idle":return true
	var f:TeamBattleView=_field();var snap:Dictionary=game.manual_state();var id:String=active_id()
	var digest:String=Worker.digest(S.job(game,id).session)
	var first:int=f.target_index;var alternative:int=-1
	for candidate in f._valid_targets:
		if candidate==first:continue
		if alternative<0 or f.actor_presentation(candidate).has("vip"):alternative=candidate
	if not ck(alternative>=0,"real alternative legal recipient") or not await _click_field(f,alternative):return false
	if not await _check_context("alternative"):return false
	var hover:int=-1
	for candidate in f.rows.keys():
		if candidate in [alternative,f.active_index] or not f.mass_label_visible(f.mass_nameplate_rect(candidate)):continue
		hover=int(candidate);break
	if not ck(hover>=0,"real separate inspection actor"):return false
	await _move_to(f,hover)
	if not ck(f.hover_index==hover and f.target_index==alternative,"physical hover does not select") or not await _check_context("hover",hover):return false
	_hover_proof=true
	if not _write_frame("target-hover"):return false
	await _zoom_input(f,hover,MOUSE_BUTTON_WHEEL_UP)
	if not ck(f.zoom_level>1.0,"actual wheel zoom input"):return false
	var zoom_hover:int=-1
	for candidate in f.rows.keys():
		if candidate in [alternative,f.active_index] or not f.mass_label_visible(f.mass_nameplate_rect(candidate)):continue
		zoom_hover=int(candidate);break
	if not ck(zoom_hover>=0,"real visible zoom inspection actor"):return false
	await _move_to(f,zoom_hover)
	if not ck(f.hover_index==zoom_hover and f.target_index==alternative,"zoom hover keeps selected target") or not await _check_context("zoom-hover",zoom_hover):return false
	_zoom_proof=true
	if not _write_frame("target-zoom"):return false
	await _zoom_input(f,zoom_hover,MOUSE_BUTTON_RIGHT)
	if not ck(is_equal_approx(f.zoom_level,1.0),"physical right-click restores whole field") or not await _rear_check(f,alternative):return false
	if not await _click_field(f,first) or not await _check_meter(f):return false
	return ck(f.target_index==first and Worker.digest(S.job(game,id).session)==digest and Worker.digest(game.manual_state())==Worker.digest(snap),"selection, hover, meter and camera never mutate canonical state")

func stop()->void:
	if _mage_case:
		_manifest["motion_samples"]=_motion_samples
		ck(_motion_samples.size()==10 and _motion_samples.all(func(sample):return sample.ok and sample.max_overlap_area==0),"ten actual motion frames with zero opaque plate contact")
	ck(_selection_proofs>=6 and _hover_proof and _zoom_proof and _rear_proof and _meter_proof,"real selected/hover/zoom footer and marker proofs, both boundaries")
	print("ROLLING_Q03_MASS_TARGET ","PASS" if failures==0 else "FAIL"," proofs=",_selection_proofs," hover=",_hover_proof," zoom=",_zoom_proof)
	super.stop()
