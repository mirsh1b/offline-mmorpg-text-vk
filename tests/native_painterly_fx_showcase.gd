extends SceneTree
## Three-skill proof, not a production release: actual prior deterministic
## Combat fixtures, same seed/actors/skills/target event and HP result as the
## first 15-skill QA showcase. Normal replay from index zero, no fabricated
## events, no user save, no alternate actor raster, no audio or music.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Painterly=preload("res://scripts/ability_painterly_fx.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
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
	signal actual_impact_finished(event_index:int,raw:Dictionary)
	func _impact(ev:Dictionary)->void:
		super._impact(ev)
		actual_impact_finished.emit(index-1,ev)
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
func shadow_checks(view:BattleView,label:String)->void:
	for j in 2:
		var body:Node2D=view.fighters[j]
		var sprite:Sprite2D=view._prototype_sprite(j)
		var shadow:Node2D=body.get_node_or_null("GroundContactShadow") as Node2D
		check(is_instance_valid(shadow) and shadow.get_parent()==body,label+" actor "+str(j)+" child contact shadow")
		if not is_instance_valid(shadow) or not is_instance_valid(sprite):continue
		check(sprite.has_meta("foot_offset"),label+" actor "+str(j)+" measured current pose foot")
		if not sprite.has_meta("foot_offset"):continue
		var sole:Vector2=sprite.transform*Vector2(sprite.get_meta("foot_offset"))
		var floor:Vector2=Vector2(sprite.get_meta("ground_floor",Vector2.ZERO))
		var local:Vector2=sole+Vector2(0,.8)
		var actual:Vector2=body.to_local(shadow.global_position)
		check(actual.distance_to(local)<=.8,label+" actor "+str(j)+" shadow exact animated foot transform "+str([actual,local]))
		check(float(sprite.get_meta("foot_alpha",0.0))>=.42,label+" actor "+str(j)+" real opaque sole")
		check(Grounded.planted_error(sprite)<=.05,label+" actor "+str(j)+" actual sole planted on intended arena floor")
		print("PAINTERLY_PLANTED ",label," actor=",j," sole=",body.to_global(sole)," arena_floor=",body.to_global(floor)," shadow=",shadow.global_position," alpha=",sprite.get_meta("foot_alpha",0.0)," source=",sprite.get_meta("foot_source","missing"))

func cue_clip(view:BattleView,index:int,phase:String)->Dictionary:
	if not is_instance_valid(view._ability_layer):return {}
	for clip in view._ability_layer.clips:
		if clip.get("phase")==phase and int(clip.cue.get("visual_event_index",-1))==index+1:return clip
	return {}
# All additional edge fixtures are real isolated Combat sessions; the user
# sees only the three pinned prior positive events in the native video.
func _edge_fixture(cls:String,seed:int,hp_scale:float,foe_class:String)->Dictionary:
	var a:Dictionary=Economy.init_player({"id":"edge_"+cls,"nick":"QA "+cls,"class_id":cls,"level":20,"avatar":0},"f2p",rng(seed+17))
	var b:Dictionary=Combat._make_enemy("edge_guard",{"enemy":"QA страж","class_id":foe_class,"level":20,"boss":true,"hp_scale":hp_scale,"attack_scale":.12,"group_size":1,"traits":["bulwark","phase"],"art_variant":"tower_guard"})
	var session:Dictionary=Combat.begin_battle([a],[b],rng(seed),[a.id],true)
	for j in 12:
		if not Combat.battle_choice(session).get("waiting",false):break
		var choice:Dictionary=legal_choice(session,"primary")
		if choice.is_empty():break
		if not Combat.battle_step(session,int(choice.target),str(choice.id)).get("ok",false):break
	return Combat.battle_result(session) if session.get("finished",false) else Combat.battle_forfeit(session)
func _collect_edge(raw:Dictionary,cls:String,out:Dictionary)->void:
	if not raw.get("ok",false):return
	var target_skill:String=EXPECTED[cls].skill
	for j in raw.get("events",[]).size():
		var ev:Dictionary=raw.events[j]
		if int(ev.actor)!=0 or str(ev.skill)!=target_skill:continue
		var kinds:Array=[]
		if str(ev.kind)=="miss":kinds.append("miss")
		elif str(ev.kind)=="attack":
			if int(ev.damage)==0 and int(ev.absorbed)>0:kinds.append("full_absorb")
			if int(ev.damage)>0 and int(ev.absorbed)>0:kinds.append("partial_absorb")
			if int(ev.damage)>0 and bool(ev.crit):kinds.append("crit")
		for kind in kinds:
			if not out.has(kind):out[kind]={"raw":raw,"index":j,"class":cls}
func _speed_replay(shell:Control,raw:Dictionary,ndx:int,rate:float,label:String)->void:
	var view:=NativeProbe.new();view.size_flags_vertical=Control.SIZE_EXPAND_FILL;view.size_flags_horizontal=Control.SIZE_EXPAND_FILL;shell.add_child(view)
	var before:String=Worker.digest(raw);var reached:=[false];var count:=[0]
	view.visible_events_changed.connect(func(n:int,terminal:bool):count[0]=n)
	view.actual_impact_finished.connect(func(i:int,ev:Dictionary):
		if i!=ndx:return
		var c:Dictionary=cue_clip(view,ndx,"impact")
		check(not c.is_empty() and Painterly.enabled(c.get("cue",{})),label+" actual impact clip")
		if not c.is_empty():
			check(int(c.cue.damage)==int(ev.damage) and int(c.cue.absorbed)==int(ev.absorbed),label+" exact damage + absorption")
			check(int(count[0])==ndx+1,label+" exact visible prefix")
			check(cue_clip(view,ndx,"windup").is_empty(),label+" no stale windup after contact")
			if str(ev.kind)=="miss":
				check(not c.cue.contact and c.cue.label=="ПРОМАХ",label+" actual miss has no contact")
				check(bool(c.cue.get("visual_miss_verified",false)) and float(c.cue.get("visual_miss_alpha",-1.0))<.01 and float(c.cue.get("visual_miss_clearance",0.0))>=16.0,label+" actual off-silhouette miss endpoint")
			if int(ev.damage)==0 and int(ev.absorbed)>0:check(c.cue.contact and c.cue.label=="БЛОК %d"%ev.absorbed and not c.cue.crit,label+" true full block, no fake HP loss")
			if int(ev.damage)>0 and int(ev.absorbed)>0:check(c.cue.contact and str(c.cue.label).contains(str(ev.damage)),label+" partial block keeps actual HP value")
			if int(ev.damage)>0 and bool(ev.crit):check(c.cue.crit and str(c.cue.label).begins_with("КРИТ!"),label+" actual crit")
		check(view._ability_layer.clips.size()<=24,label+" bounded clips")
		reached[0]=true
		print("PAINTERLY_EDGE_ACTUAL ",label," rate=",rate," event_index=",i," skill=",ev.skill," kind=",ev.kind," HP=",ev.damage," absorb=",ev.absorbed," crit=",ev.crit)
	)
	view.set_speed(rate);view.play(raw)
	var deadline:int=Time.get_ticks_msec()+7000
	while not bool(reached[0]) and view.running and Time.get_ticks_msec()<deadline:await process_frame
	check(reached[0],label+" actual canonical event reached")
	view.skip();await process_frame
	check(view._ability_layer.clips.is_empty() and view._prototype_active_actor==-1,label+" skip cleanup")
	for body in view.fighters:check(body.scale==Vector2.ONE and is_equal_approx(body.position.y,358.0),label+" restored grounded pose")
	check(Worker.digest(raw)==before,label+" immutable raw result")
	view.queue_free();await process_frame
func _skip_anticipation(shell:Control)->void:
	var view:=NativeProbe.new();view.size_flags_vertical=Control.SIZE_EXPAND_FILL;shell.add_child(view)
	var raw:Dictionary=raw_results[0];var ndx:int=int(EXPECTED.warrior.index);var before:String=Worker.digest(raw);var started:=[false];var count:=[0]
	view.actual_event_started.connect(func(i:int,_ev:Dictionary):
		if i==ndx:started[0]=true
	)
	view.visible_events_changed.connect(func(n:int,_terminal:bool):count[0]=n)
	view.set_speed(1.0);view.play(raw)
	var deadline:int=Time.get_ticks_msec()+10000
	while (not bool(started[0]) or cue_clip(view,ndx,"windup").is_empty()) and view.running and int(count[0])<=ndx and Time.get_ticks_msec()<deadline:await process_frame
	check(started[0] and int(count[0])==ndx and not cue_clip(view,ndx,"windup").is_empty(),"skip during actual pre-impact anticipation")
	view.skip();await process_frame
	check(view._ability_layer.clips.is_empty() and view._prototype_active_actor==-1 and view.completed,"skip clears actual active approach/brush")
	for body in view.fighters:check(body.scale==Vector2.ONE and is_equal_approx(body.position.y,358.0),"skip restores grounded pose")
	check(Worker.digest(raw)==before,"skip never modifies canonical raw result")
	view.queue_free();await process_frame
func _extra_headless_checks(shell:Control)->void:
	# Same pinned target event at both compressed playback speeds.
	for rate in [8.0,16.0]:
		for i in CLASSES.size():
			var cls:String=CLASSES[i]
			await _speed_replay(shell,raw_results[i],int(EXPECTED[cls].index),rate,"same real "+cls+" ×"+str(int(rate)))
	var edges:Dictionary={}
	for i in CLASSES.size():_collect_edge(raw_results[i],CLASSES[i],edges)
	for n in 24:
		if edges.size()>=4:break
		var cls:String=CLASSES[n%CLASSES.size()]
		var scale_value:float=[5.5,2.2,3.4,8.0][int(n/3)%4]
		var raw:Dictionary=_edge_fixture(cls,81001+n,scale_value,"assassin" if n%4==0 else "warrior")
		_collect_edge(raw,cls,edges)
	for key in ["miss","full_absorb","partial_absorb","crit"]:
		check(edges.has(key),"actual generated edge case "+key)
		if edges.has(key):
			var e:Dictionary=edges[key]
			await _speed_replay(shell,e.raw,int(e.index),8.0,"actual "+key+" "+str(e["class"]))
	await _skip_anticipation(shell)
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
	var flame:Image=Painterly._stamps["flame"].get_image()
	var core_alpha:float=1.0
	for y in range(40,56):
		for x in range(40,56):core_alpha=minf(core_alpha,flame.get_pixel(x,y).a)
	check(core_alpha>=.85,"solid smooth flame core, no visibility-breaking lattice")
	print("PAINTERLY_FLAME_CORE_MIN_ALPHA ",core_alpha)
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
			if int(state.started)>=0 and int(state.impact)<0 and not bool(state.windup) and not cue_clip(view,event_index,"windup").is_empty():
				var c:Dictionary=cue_clip(view,event_index,"windup")
				check(not c.is_empty() and Painterly.enabled(c.get("cue",{})),cls+" actual painterly windup")
				if not c.is_empty():
					check(Vector2(c.a).is_finite() and Vector2(c.b).is_finite(),cls+" finite actual pose anchors")
					check(view._prototype_active_actor==0 and is_equal_approx(view.fighters[0].position.y,358.0),cls+" actual grounded actor")
					check(int(state.count)==event_index,cls+" windup has not exposed future event")
					if str(expected.style)!="fire_wave":check(c.has("body"),cls+" windup follows actual body")
					if cls=="mage":check(float(c.cue.get("visual_release_alpha",0.0))>=.44,"mage release on actual forward arm-height opaque contour (visual hand checked in native)")
					if cls=="berserker":
						var sprite:Sprite2D=view._prototype_sprite(0)
						var mask:Texture2D=Art.weapon_mask(raw.a,int(sprite.get_meta("pose_size",290)),int(raw.a.get("avatar",0)),"attack")
						check(mask!=null and Painterly._anchors.has("%d:blade"%mask.get_instance_id()),cls+" actual fitted weapon alpha-mask anchor measured")
					print("PAINTERLY_ANCHOR ",cls," from=",c.a," to=",c.b," actual_body=",view.fighters[0].position," phase=windup")
				shadow_checks(view,cls+" windup")
				state.windup=true;await capture(cls,"windup")
			if int(state.impact)>=0 and not bool(state.impact_proof) and now-int(state.impact)>=65:
				var c:Dictionary=cue_clip(view,event_index,"impact")
				check(not c.is_empty() and Painterly.enabled(c.get("cue",{})),cls+" actual painted impact")
				if not c.is_empty():
					check(int(c.cue.damage)==int(expected.damage) and int(c.cue.absorbed)==0,cls+" exact raw HP/absorb")
					check(int(state.count)>=event_index+1,cls+" impact after visible canonical prefix")
					check(cue_clip(view,event_index,"windup").is_empty(),cls+" matched windup retired")
					if cls!="mage":check(Vector2(c.a).distance_to(Vector2(c.b))<=60.0,cls+" actual weapon/body front approaches target in physical contact range")
					if cls=="berserker":check(float(c.cue.get("visual_contact_alpha",0.0))>=.44,"cleave impact lies on measured target alpha contour")
					check(is_equal_approx(view.fighters[0].position.y,358.0),cls+" real grounded impact")
					print("PAINTERLY_ANCHOR ",cls," from=",c.a," to=",c.b," actual_body=",view.fighters[0].position," phase=impact")
				check(view._ability_layer.clips.size()<=24,cls+" transient clip cap")
				shadow_checks(view,cls+" impact")
				state.impact_proof=true;await capture(cls,"impact")
		check(bool(state.windup) and bool(state.impact_proof),cls+" real sequential windup and impact proof")
		if not bool(state.impact_proof):die("target event not visibly reached "+cls);return
		await create_timer(.40).timeout
		view.skip();await process_frame
		check(view._ability_layer.clips.is_empty() and view._prototype_active_actor==-1,cls+" skip clears presentation")
		for body in view.fighters:check(body.scale==Vector2.ONE and is_equal_approx(body.position.y,358.0),cls+" grounded settled body and recoil reset")
		check(Worker.digest(raw)==source_hash and game.rng.state==initial_rng,cls+" canonical result and Game RNG unchanged")
		view.queue_free();await process_frame
	if headless_only:await _extra_headless_checks(shell)
	check(game.rng.state==initial_rng,"extended prototype presentation keeps Game RNG unchanged")
	check(Painterly._stamps.size()==4 and Painterly._anchors.size()<=96 and Painterly._contact_images.size()<=8,"bounded texture, geometry and actual contour caches")
	print("NATIVE_PAINTERLY_SHOWCASE ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," styles=3 elapsed_ms=",Time.get_ticks_msec()-video_start," renderer=",DisplayServer.get_name()," git=",source_sha," save_enabled=",game.save_enabled)
	quit(0 if failures==0 else 1)
