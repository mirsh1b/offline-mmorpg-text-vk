extends SceneTree
## Three-skill proof, not a production release: actual prior deterministic
## Combat fixtures, same seed/actors/skills/target event and HP result as the
## first 15-skill QA showcase. Normal replay from index zero, no fabricated
## events, no user save, no alternate actor raster, no audio or music.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Painterly=preload("res://scripts/ability_painterly_fx.gd")
const Art=preload("res://scripts/art.gd")
const CLASSES=["warrior","mage","berserker"]
# Measured from the first actual native showcase log, not hand-authored HP.
const EXPECTED={
	"warrior":{"seed_index":0,"name":"ВОИН","skill":"Щитовой удар","style":"shield_bash","index":9,"damage":262},
	"mage":{"seed_index":2,"name":"МАГ","skill":"Огненная волна","style":"fire_wave","index":7,"damage":430},
	"berserker":{"seed_index":3,"name":"БЕРСЕРК","skill":"Рассекающий удар","style":"cleave","index":7,"damage":390}
}
class NativeProbe extends BattleView:
	signal actual_event_started(event_index:int,raw:Dictionary)
	func _step()->void:
		if running and not completed and index<events.size():actual_event_started.emit(index,events[index])
		super._step()
var ready_path:String=""
var recorder_path:String=""
var proof_dir:String=""
var source_sha:String=""
var headless_only:bool=false
var heading:Label
var progress_label:Label
var video_start:int=0
var checks:int=0
var failures:int=0
var raw_results:Array[Dictionary]=[]

func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("PAINTERLY_QA_FAIL ",msg)
func die(msg:String)->void:
	printerr("NATIVE_PAINTERLY_FAIL ",msg);quit(1)
func rng(seed:int)->RandomNumberGenerator:
	var r:=RandomNumberGenerator.new();r.seed=seed;return r
func make_actor(id:String,cls:String,seed:int)->Dictionary:
	return Economy.init_player({"id":id,"nick":str(Combat.CLASS_DATA[cls]["name"]),"class_id":cls,"level":35,"avatar":0},"f2p",rng(seed))
func legal_choice(s:Dictionary,preferred:String)->Dictionary:
	var c:Dictionary=Combat.battle_choice(s)
	for key in [preferred,"utility","primary","basic"]:
		for skill in c.get("skills",[]):
			if skill.get("id")==key and not skill.get("target_indices",[]).is_empty():return {"id":key,"target":skill["target_indices"][0]}
	return {}
func fixture(cls:String,i:int)->Dictionary:
	# Byte-for-byte same fixture logic and seed index as the first showcase.
	var a:Dictionary=make_actor("showcase_"+cls,cls,341+i)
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
func capture(cls:String,phase:String)->void:
	if headless_only:return
	await RenderingServer.frame_post_draw
	var frame:Image=root.get_texture().get_image()
	check(frame!=null and not frame.is_empty(),cls+" "+phase+" actual viewport")
	if frame==null or frame.is_empty():return
	check(frame.get_size()==Vector2i(1920,1080),cls+" "+phase+" exact native resolution")
	var path:String=proof_dir.path_join("native_painterly_%s_%s.png"%[cls,phase])
	check(frame.save_png(path)==OK,cls+" "+phase+" raw PNG saved")
	print("NATIVE_PAINTERLY_PROOF ",path," ",frame.get_size())
func cue_clip(view:BattleView,index:int,phase:String)->Dictionary:
	if not is_instance_valid(view._ability_layer):return {}
	for clip in view._ability_layer.clips:
		if clip.get("phase")==phase and int(clip.cue.get("visual_event_index",-1))==index+1:return clip
	return {}
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ready="):ready_path=arg.trim_prefix("--ready=")
		if arg.begins_with("--recording="):recorder_path=arg.trim_prefix("--recording=")
		if arg.begins_with("--proof-dir="):proof_dir=arg.trim_prefix("--proof-dir=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
		if arg=="--headless-only":headless_only=true
	if source_sha.is_empty():die("source sha required");return
	if not headless_only and (DisplayServer.get_name()=="headless" or ready_path.is_empty() or recorder_path.is_empty() or proof_dir.is_empty()):die("native display + isolated recorder paths required");return
	root.borderless=not headless_only;root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.save_path="user://native_painterly_isolated.save"
	var initial_rng:int=game.rng.state
	# Prewarm a fixed four-mask texture cache before any recording. No new
	# randomness or scene data. The actual engine result is then replayed.
	Painterly.prepare()
	check(Painterly._stamps.size()==4,"bounded reusable four brush stamps")
	for cls in CLASSES:
		var expected:Dictionary=EXPECTED[cls];var raw:Dictionary=fixture(cls,int(expected.seed_index));var event_index:int=int(expected.index)
		if not raw.get("ok",false) or raw.get("events",[]).size()<=event_index:die("actual prior fixture unavailable "+cls);return
		var ev:Dictionary=raw.events[event_index]
		if int(ev.actor)!=0 or str(ev.kind)!="attack" or str(ev.skill)!=expected.skill or int(ev.damage)!=int(expected.damage) or int(ev.absorbed)!=0:die("prior real event/damage differs "+cls+" "+str(ev));return
		check(int(ev.damage)>0,cls+" exact prior actual positive damage")
		raw_results.append(raw)
		print("PAINTERLY_CANONICAL_FIXTURE ",cls," index=",event_index," HP=",ev.damage," hash=",Worker.digest(raw))
	var shell:=VBoxContainer.new();shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shell.add_theme_constant_override("separation",0);root.add_child(shell)
	var bar:=PanelContainer.new();bar.custom_minimum_size.y=58;shell.add_child(bar)
	var skin:=StyleBoxFlat.new();skin.bg_color=Color("141f28");skin.border_color=Color("5a6c76");skin.border_width_bottom=1;skin.content_margin_left=22;skin.content_margin_right=22;bar.add_theme_stylebox_override("panel",skin)
	var h:=HBoxContainer.new();bar.add_child(h)
	heading=Label.new();heading.add_theme_font_override("font",Art.battle_font());heading.add_theme_font_size_override("font_size",27);heading.add_theme_color_override("font_color",Color("e8d1a0"));heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;heading.text="Рубеж · три умения · живописный прототип";h.add_child(heading)
	progress_label=Label.new();progress_label.add_theme_font_override("font",Art.battle_font());progress_label.add_theme_font_size_override("font_size",19);progress_label.add_theme_color_override("font_color",Color("c3d6e0"));progress_label.text="QA · 0/3";h.add_child(progress_label)
	await process_frame
	if not headless_only:
		await RenderingServer.frame_post_draw
		if not marker(ready_path):die("cannot write actual recorder-ready marker");return
		var recorder_deadline:int=Time.get_ticks_msec()+15000
		while not FileAccess.file_exists(recorder_path) and Time.get_ticks_msec()<recorder_deadline:await process_frame
		if not FileAccess.file_exists(recorder_path):die("native recorder not attached");return
	video_start=Time.get_ticks_msec()
	for i in CLASSES.size():
		var cls:String=CLASSES[i];var raw:Dictionary=raw_results[i];var expected:Dictionary=EXPECTED[cls];var event_index:int=int(expected.index)
		var source_hash:String=Worker.digest(raw)
		var view:=NativeProbe.new();view.size_flags_vertical=Control.SIZE_EXPAND_FILL;view.size_flags_horizontal=Control.SIZE_EXPAND_FILL;shell.add_child(view)
		var state:Dictionary={"started":-1,"impact":-1,"count":0,"terminal":false,"windup":false,"impact_proof":false}
		view.actual_event_started.connect(func(ndx:int,ev:Dictionary):
			heading.text="%s · %s%s"%[expected.name,"" if int(ev.actor)==0 else "Соперник: ",str(ev.skill)]
			if ndx==event_index:state.started=Time.get_ticks_msec()
		)
		view.visible_events_changed.connect(func(count:int,terminal:bool):
			state.count=count;state.terminal=terminal
			if not terminal and count==event_index+1:
				state.impact=Time.get_ticks_msec()
				progress_label.text="QA · %d/3"%[i+1]
				print("NATIVE_PAINTERLY_VISIBLE class=",cls," event_index=",event_index," skill=",expected.skill," raw_HP_damage=",raw.events[event_index].damage," raw_absorbed=",raw.events[event_index].absorbed," impact_ms=",int(state.impact)-video_start)
		)
		heading.text="%s · фактический повтор"%expected.name
		view.set_speed(1.0);view.play(raw)
		var deadline:int=Time.get_ticks_msec()+16000
		while not bool(state.impact_proof) and not bool(state.terminal) and Time.get_ticks_msec()<deadline:
			await process_frame
			var now:int=Time.get_ticks_msec()
			if int(state.started)>=0 and int(state.impact)<0 and not bool(state.windup) and now-int(state.started)>=70:
				var c:Dictionary=cue_clip(view,event_index,"windup")
				check(not c.is_empty() and Painterly.enabled(c.get("cue",{})),cls+" actual painterly windup")
				if not c.is_empty():
					check(Vector2(c.a).is_finite() and Vector2(c.b).is_finite(),cls+" finite actual pose anchors")
					check(view._prototype_active_actor==0 and is_equal_approx(view.fighters[0].position.y,358.0),cls+" actual grounded actor")
					check(int(state.count)==event_index,cls+" windup has not exposed future event")
					if str(expected.style)!="fire_wave":check(c.has("body"),cls+" windup follows actual body")
					if cls in ["mage","berserker"]:
						var sprite:Sprite2D=view._prototype_sprite(0)
						var mask:Texture2D=Art.weapon_mask(raw.a,int(sprite.get_meta("pose_size",290)),int(raw.a.get("avatar",0)),"attack" if cls=="berserker" else "idle")
						var mode:String="blade" if cls=="berserker" else "staff"
						check(mask!=null and Painterly._anchors.has("%d:%s"%[mask.get_instance_id(),mode]),cls+" actual fitted weapon alpha-mask anchor measured")
					print("PAINTERLY_ANCHOR ",cls," from=",c.a," to=",c.b," actual_body=",view.fighters[0].position," phase=windup")
				state.windup=true;await capture(cls,"windup")
			if int(state.impact)>=0 and not bool(state.impact_proof) and now-int(state.impact)>=65:
				var c:Dictionary=cue_clip(view,event_index,"impact")
				check(not c.is_empty() and Painterly.enabled(c.get("cue",{})),cls+" actual painted impact")
				if not c.is_empty():
					check(int(c.cue.damage)==int(expected.damage) and int(c.cue.absorbed)==0,cls+" exact raw HP/absorb")
					check(int(state.count)>=event_index+1,cls+" impact after visible canonical prefix")
					check(cue_clip(view,event_index,"windup").is_empty(),cls+" matched windup retired")
					if cls!="mage":check(absf(Vector2(c.a).x-Vector2(c.b).x)<=60.0,cls+" actual weapon/body front approaches target in contact range")
					check(is_equal_approx(view.fighters[0].position.y,358.0),cls+" real grounded impact")
					print("PAINTERLY_ANCHOR ",cls," from=",c.a," to=",c.b," actual_body=",view.fighters[0].position," phase=impact")
				check(view._ability_layer.clips.size()<=24,cls+" transient clip cap")
				state.impact_proof=true;await capture(cls,"impact")
		check(bool(state.windup) and bool(state.impact_proof),cls+" real sequential windup and impact proof")
		if not bool(state.impact_proof):die("target event not visibly reached "+cls);return
		await create_timer(.40).timeout
		view.skip();await process_frame
		check(view._ability_layer.clips.is_empty() and view._prototype_active_actor==-1,cls+" skip clears presentation")
		for body in view.fighters:check(body.scale==Vector2.ONE and is_equal_approx(body.position.y,358.0),cls+" grounded settled body and recoil reset")
		check(Worker.digest(raw)==source_hash and game.rng.state==initial_rng,cls+" canonical result and Game RNG unchanged")
		view.queue_free();await process_frame
	check(Painterly._stamps.size()==4 and Painterly._anchors.size()<=96,"bounded texture and geometrical caches")
	print("NATIVE_PAINTERLY_SHOWCASE ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," styles=3 elapsed_ms=",Time.get_ticks_msec()-video_start," renderer=",DisplayServer.get_name()," git=",source_sha," save_enabled=",game.save_enabled)
	quit(0 if failures==0 else 1)
