extends SceneTree
## Native QA footage of the actual BattleView. All actions and outcomes come
## from real Combat, all 15 class skill styles play in order at ×1. No user
## save, no external art, no replacement actor pose, no audio or music.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Presentation=preload("res://scripts/ability_event_presentation.gd")
const Art=preload("res://scripts/art.gd")
const CLASSES=["warrior","assassin","mage","berserker","archer"]
const TITLES={"warrior":"ВОИН","assassin":"УБИЙЦА","mage":"МАГ","berserker":"БЕРСЕРК","archer":"ЛУЧНИК"}
class NativeProbe extends BattleView:
	signal actual_event_started(event_index:int,raw:Dictionary)
	func _step()->void:
		if running and not completed and index<events.size():actual_event_started.emit(index,events[index])
		super._step()
var ready_path:String=""
var recorder_path:String=""
var proof_dir:String=""
var source_sha:String=""
var shell:VBoxContainer
var heading:Label
var progress_label:Label
var video_start:int=0
var total_shown:Dictionary={}
var raw_results:Array[Dictionary]=[]
func _initialize()->void:_run.call_deferred()
func die(msg:String)->void:
	printerr("NATIVE_ABILITY_FAIL ",msg);quit(1)
func rng(seed:int)->RandomNumberGenerator:
	var r:=RandomNumberGenerator.new();r.seed=seed;return r
func make_actor(id:String,cls:String,seed:int)->Dictionary:
	var a:Dictionary=Economy.init_player({"id":id,"nick":str(Combat.CLASS_DATA[cls]["name"]),"class_id":cls,"level":35,"avatar":0},"f2p",rng(seed))
	# Explicit ordinary detached QA actor, no fabricated tier or pose. The
	# real equipped/base-raster selection is whatever the game normally uses.
	return a
func legal_choice(s:Dictionary,preferred:String)->Dictionary:
	var c:Dictionary=Combat.battle_choice(s)
	for key in [preferred,"utility","primary","basic"]:
		for skill in c.get("skills",[]):
			if skill.get("id")==key and not skill.get("target_indices",[]).is_empty():return {"id":key,"target":skill["target_indices"][0]}
	return {}
func fixture(cls:String,i:int)->Dictionary:
	var a:Dictionary=make_actor("showcase_"+cls,cls,341+i)
	# A real enemy built by the same combat engine with durable QA HP and
	# weak attack. This is a training encounter, not a fictional live match.
	var b:Dictionary=Combat._make_enemy("showcase_guard_"+cls,{"enemy":"Страж испытания","class_id":"warrior","level":35,"boss":true,"hp_scale":5.5,"attack_scale":.14,"group_size":1,"traits":[],"art_variant":"tower_guard"})
	var session:Dictionary=Combat.begin_battle([a],[b],rng(72119+i),[a["id"]],true)
	var selected:Dictionary={}
	for turn in range(18):
		if not Combat.battle_choice(session).get("waiting",false):break
		var choice:Dictionary=legal_choice(session,"primary" if not selected.has("primary") else ("utility" if not selected.has("utility") else "basic"))
		if choice.is_empty():break
		if not Combat.battle_step(session,int(choice["target"]),str(choice["id"])).get("ok",false):break
		selected[choice["id"]]=true
	return Combat.battle_result(session) if session.get("finished",false) else Combat.battle_auto(session)
func marker(path:String)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_string("ready\n");f.flush();return true
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ready="):ready_path=arg.trim_prefix("--ready=")
		if arg.begins_with("--recording="):recorder_path=arg.trim_prefix("--recording=")
		if arg.begins_with("--proof-dir="):proof_dir=arg.trim_prefix("--proof-dir=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	if DisplayServer.get_name()=="headless" or ready_path.is_empty() or recorder_path.is_empty() or proof_dir.is_empty() or source_sha.is_empty():die("native display + isolated recorder paths required");return
	root.borderless=true;root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.save_path="user://native_ability_showcase_isolated.save"
	var initial_rng:int=game.rng.state
	# Prepare actual canonical results before recording; verify real successful
	# attack events for each target style. The playback will consume every
	# intervening raw event normally at ×1, not seek to fabricated frames.
	for i in CLASSES.size():
		var cls:String=CLASSES[i];var raw:Dictionary=fixture(cls,i);var needed:Dictionary={}
		for skill in Presentation.DIRECT:
			if Presentation.DIRECT[skill][0]==cls:needed[skill]=false
		for ev in raw.get("events",[]):
			if ev.get("actor")==0 and ev.get("kind")=="attack" and int(ev.get("damage",0))>0 and needed.has(ev.get("skill")):needed[ev["skill"]]=true
		if not raw.get("ok",false) or needed.values().has(false):die("actual successful skill coverage unavailable "+cls+" "+str(needed));return
		raw_results.append(raw)
	# A minimal QA header around the actual game BattleView renderer.
	shell=VBoxContainer.new();shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shell.add_theme_constant_override("separation",0);root.add_child(shell)
	var bar:=PanelContainer.new();bar.custom_minimum_size.y=58;shell.add_child(bar)
	var skin:=StyleBoxFlat.new();skin.bg_color=Color("141f28");skin.border_color=Color("5a6c76");skin.border_width_bottom=1;skin.content_margin_left=22;skin.content_margin_right=22;bar.add_theme_stylebox_override("panel",skin)
	var h:=HBoxContainer.new();bar.add_child(h)
	heading=Label.new();heading.add_theme_font_override("font",Art.battle_font());heading.add_theme_font_size_override("font_size",27);heading.add_theme_color_override("font_color",Color("e8d1a0"));heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;heading.text="Рубеж · фактические умения · подготовка";h.add_child(heading)
	progress_label=Label.new();progress_label.add_theme_font_override("font",Art.battle_font());progress_label.add_theme_font_size_override("font_size",19);progress_label.add_theme_color_override("font_color",Color("c3d6e0"));progress_label.text="QA · ×1 · 0/15";h.add_child(progress_label)
	await process_frame;await RenderingServer.frame_post_draw
	if not marker(ready_path):die("cannot write actual recorder-ready marker");return
	var deadline:int=Time.get_ticks_msec()+15000
	while not FileAccess.file_exists(recorder_path) and Time.get_ticks_msec()<deadline:await process_frame
	if not FileAccess.file_exists(recorder_path):die("native recorder not attached");return
	video_start=Time.get_ticks_msec()
	for i in CLASSES.size():
		var cls:String=CLASSES[i];var raw:Dictionary=raw_results[i];var source_hash:String=Worker.digest(raw)
		var view:=NativeProbe.new();view.size_flags_vertical=Control.SIZE_EXPAND_FILL;view.size_flags_horizontal=Control.SIZE_EXPAND_FILL;shell.add_child(view)
		var class_seen:Dictionary={};var class_proof:=[false];var proof_pending:Array=[];var started_at:Dictionary={};var ended:=[false]
		view.actual_event_started.connect(func(event_index:int,ev:Dictionary):
			var own:bool=int(ev.get("actor",-1))==0
			heading.text="%s · %s%s"%[TITLES[cls],"" if own else "Соперник: ",str(ev.get("skill",""))]
			started_at[event_index]=Time.get_ticks_msec()-video_start
		)
		view.visible_events_changed.connect(func(count:int,terminal:bool):
			if terminal:ended[0]=true;return
			if count<=0 or count>raw["events"].size():return
			var ev:Dictionary=raw["events"][count-1];var skill:String=str(ev.get("skill",""))
			if int(ev.get("actor",-1))!=0 or ev.get("kind")!="attack" or int(ev.get("damage",0))<=0 or not Presentation.DIRECT.has(skill) or Presentation.DIRECT[skill][0]!=cls or class_seen.has(skill):return
			class_seen[skill]=true;total_shown[skill]=true
			progress_label.text="QA · ×1 · %d/15"%total_shown.size()
			print("NATIVE_ABILITY_VISIBLE class=",cls," skill=",skill," event_index=",count-1," start_ms=",started_at.get(count-1,-1)," impact_ms=",Time.get_ticks_msec()-video_start," raw_HP_damage=",ev["damage"]," raw_absorbed=",ev["absorbed"]," style=",Presentation.DIRECT[skill][1])
			if not bool(class_proof[0]) and class_seen.size()>=2:class_proof[0]=true;proof_pending.append(skill)
		)
		heading.text="%s · фактический повтор"%TITLES[cls]
		view.set_speed(1.0);view.play(raw)
		deadline=Time.get_ticks_msec()+18000
		while class_seen.size()<3 and not bool(ended[0]) and Time.get_ticks_msec()<deadline:
			await process_frame
			if not proof_pending.is_empty():
				proof_pending.clear();await RenderingServer.frame_post_draw
				var frame:Image=root.get_texture().get_image()
				if frame==null or frame.is_empty() or frame.get_size()!=Vector2i(1920,1080):die("native viewport proof missing");return
				var filename:String=proof_dir.path_join("native_fx_%s.png"%cls)
				if frame.save_png(filename)!=OK:die("native viewport PNG save failed");return
				print("NATIVE_ABILITY_PROOF ",filename," ",frame.get_size())
		if class_seen.size()!=3:die("actual replay did not visibly reach all three skills "+cls+" "+str(class_seen));return
		await create_timer(.48).timeout # let the genuine final impact finish
		if Worker.digest(raw)!=source_hash or game.rng.state!=initial_rng:die("actual source or Game RNG changed");return
		view.queue_free();await process_frame
	if total_shown.size()!=15:die("not all fifteen actual skills visibly replayed");return
	print("NATIVE_ABILITY_SHOWCASE_OK styles=",total_shown.size()," elapsed_ms=",Time.get_ticks_msec()-video_start," renderer=",RenderingServer.get_video_adapter_name()," git=",source_sha," save_enabled=",game.save_enabled)
	quit(0)
