extends SceneTree
## Actual solo-only painterly proof. Same canonical class fixtures as the old
## 15-skill showcase; never substitute a hit, actor, pose or event. Optional
## silent native recorder at ×1 and focused headless ×8/×16 actual prefix gate.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Presentation=preload("res://scripts/ability_event_presentation.gd")
const Painterly=preload("res://scripts/ability_painterly_fx.gd")
const Choreography=preload("res://scripts/ability_choreography.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const Art=preload("res://scripts/art.gd")
const CLASSES=["warrior","assassin","mage","berserker","archer"]
const TITLES={"warrior":"ВОИН","assassin":"УБИЙЦА","mage":"МАГ","berserker":"БЕРСЕРК","archer":"ЛУЧНИК"}
class Probe extends BattleView:
	signal actual_event_started(event_index:int,raw:Dictionary)
	signal actual_impact_finished(event_index:int,raw:Dictionary)
	func _step()->void:
		if running and not completed and index<events.size():actual_event_started.emit(index,events[index])
		super._step()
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
var checks:int=0
var failures:int=0
var raw_results:Array[Dictionary]=[]
var visible_styles:Dictionary={}
var actual_statuses:Dictionary={}
var actual_passives:Dictionary={}
var native_windup_count:int=0
var native_impact_count:int=0
var video_start:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("GROUNDED_ALL15_FAIL ",msg)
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
func cue_clip(view:BattleView,index:int,phase:String)->Dictionary:
	if not is_instance_valid(view._ability_layer):return {}
	for clip in view._ability_layer.clips:
		if clip.get("phase")==phase and int(clip.cue.get("visual_event_index",-1))==index+1:return clip
	return {}
func ground_ok(view:BattleView)->bool:
	if view.fighters.size()!=2:return false
	for j in 2:
		var body:Node2D=view.fighters[j]
		if not is_equal_approx(body.position.y,358.0) or not body.scale.is_equal_approx(Vector2.ONE):return false
		for sp in view.group_sprites[j]:
			if Grounded.planted_error(sp)>.05 or float(sp.get_meta("foot_alpha",0.0))<.42:return false
	return true
func actual_frame(view:BattleView,cls:String,index:int,style:String,phase:String)->bool:
	if headless_only:return true
	await RenderingServer.frame_post_draw
	var clip:Dictionary=cue_clip(view,index,phase)
	if clip.is_empty():return false
	var img:Image=root.get_texture().get_image()
	check(img!=null and not img.is_empty() and img.get_size()==Vector2i(1920,1080),"actual native PNG "+style+" "+phase)
	if img==null or img.is_empty():return false
	var path:String=proof_dir.path_join("native_grounded_%s_%s_%s.png"%[cls,style,phase])
	check(img.save_png(path)==OK,"actual raw PNG saved "+style+" "+phase)
	print("GROUNDED_ALL15_RAW_FRAME ",path," exact_event=",index," phase=",phase," age=",clip.age," from=",clip.a," to=",clip.b)
	return true
func replay_class(shell:Control,raw:Dictionary,cls:String,rate:float)->void:
	var needed:Dictionary={}
	for skill in Presentation.DIRECT:
		if str(Presentation.DIRECT[skill][0])==cls:needed[skill]=false
	var result_hash:String=Worker.digest(raw);var pre:Dictionary=Presentation.initial_rows(raw)
	var view:=Probe.new();view.size_flags_vertical=Control.SIZE_EXPAND_FILL;view.size_flags_horizontal=Control.SIZE_EXPAND_FILL;shell.add_child(view)
	var state:Dictionary={"count":0,"terminal":false,"started":-1,"windup":false,"all_ground":true,"arrows_ok":true,"arrow_seen":false,"motion_seen":false,"last_own_skill":"","recovered":{}}
	var class_seen:Dictionary={};var pending:Array=[];var images:Dictionary={}
	view.actual_event_started.connect(func(i:int,ev:Dictionary):
		if not str(state.last_own_skill).is_empty():
			var previous:String=str(state.last_own_skill)
			var returned:bool=view.fighters[0].position.distance_to(Vector2(305,358))<.05 and ground_ok(view)
			if cls in ["archer","berserker"]:returned=returned and str(view._prototype_sprite(0).get_meta("visual_pose","idle"))=="idle"
			check(returned,"actual normal recovery before next event "+previous)
			if returned:state.recovered[previous]=true
			state.last_own_skill=""
		state.started=i
		heading.text="%s · %s%s"%[TITLES[cls],"" if int(ev.actor)==0 else "Соперник: ",str(ev.skill)]
	)
	view.visible_events_changed.connect(func(c:int,t:bool):state.count=c;state.terminal=t)
	view.actual_impact_finished.connect(func(i:int,ev:Dictionary):
		var skill:String=str(ev.skill)
		var a:int=int(ev.actor);var b:int=int(ev.target)
		var expected:Dictionary=Presentation.describe(ev,pre.get(a,{}),pre.get(b,{}))
		Presentation.observe(pre,ev)
		var clip:Dictionary=cue_clip(view,i,"impact")
		if not expected.is_empty() and not expected.direct and str(expected.style) in Painterly.STATUSES:
			check(not clip.is_empty() and Painterly.status_enabled(clip.get("cue",{})),"actual separate status painterly cue "+str(ev.kind)+" "+skill)
			if not clip.is_empty():
				check(clip.cue.label==expected.label and clip.cue.damage==ev.damage and clip.cue.absorbed==ev.absorbed,"actual status label, HP and absorbed exact")
				actual_statuses[expected.style]=true
		if not clip.is_empty():
			check(clip.cue.passives==expected.get("passives",[]),"actual sequential passive metadata only")
			for passive in clip.cue.passives:actual_passives[str(passive.style)]=true
		if int(ev.actor)!=0 or str(ev.kind)!="attack" or int(ev.damage)<=0 or not needed.has(skill) or class_seen.has(skill):return
		check(not clip.is_empty() and Painterly.enabled(clip.get("cue",{})),"actual painterly impact "+cls+" "+skill+" x"+str(rate))
		if not clip.is_empty():
			var c:Dictionary=clip.cue
			check(c.style==Presentation.DIRECT[skill][1] and c.actor==ev.actor and c.target==ev.target,"actual distinct exact class/skill/actor/target "+skill)
			check(c.damage==ev.damage and c.absorbed==ev.absorbed and int(state.count)==i+1,"actual exact damage/absorb/visible prefix "+skill)
			check(cue_clip(view,i,"windup").is_empty(),"actual matching stale windup removed "+skill)
			check(float(c.get("visual_contact_alpha",0.0))>=.44,"actual opaque target contour "+skill)
			if cls=="mage":check(float(c.get("visual_release_alpha",0.0))>=.44,"actual forward arm-height alpha release "+skill)
			if not str(c.style) in Painterly.RANGED:check(Vector2(clip.a).distance_to(Vector2(clip.b))<=60.0,"actual grounded physical contact range "+skill)
			if cls in ["archer","berserker"]:check(str(view._prototype_sprite(0).get_meta("visual_pose","idle"))=="attack","actual approved attack pose at contact "+skill)
			if cls!="archer":check(view.fighters[0].position.distance_to(Vector2(305,358))>1.0 or absf(view._prototype_sprite(0).rotation)>.025,"actual nonzero grounded approach/cast at contact "+skill)
			check(view._ability_layer.clips.size()<=24,"bounded active effects")
			visible_styles["%d:%s"%[roundi(rate),str(c.style)]]=true
			print("GROUNDED_ALL15_VISIBLE class=",cls," rate=",rate," exact_event=",i," skill=",skill," style=",c.style," raw_damage=",ev.damage," raw_absorbed=",ev.absorbed," contact_alpha=",c.get("visual_contact_alpha",0)," distance=",Vector2(clip.a).distance_to(Vector2(clip.b))," time_ms=",Time.get_ticks_msec()-video_start)
		class_seen[skill]=true;state.last_own_skill=skill;pending.append({"i":i,"style":Presentation.DIRECT[skill][1]})
		progress_label.text="QA · ×%d · %d/15"%[roundi(rate),class_seen.size()]
	)
	view.set_speed(rate);view.play(raw)
	var deadline:int=Time.get_ticks_msec()+(30000 if rate==1.0 else 9000)
	while not bool(state.terminal) and Time.get_ticks_msec()<deadline:
		await process_frame
		if not ground_ok(view):state.all_ground=false
		var active:int=int(state.started)
		if active>=0 and active<raw.events.size() and int(raw.events[active].actor)==0 and needed.has(str(raw.events[active].skill)):
			var style:String=Presentation.DIRECT[str(raw.events[active].skill)][1]
			if view.fighters[0].position.distance_to(Vector2(305,358))>1.0:state.motion_seen=true
			var wind:Dictionary=cue_clip(view,active,"windup")
			if not wind.is_empty():
				check(int(state.count)==active,"windup cannot expose future event")
				check(absf(float(wind.span)-float(Choreography.profile(style).strike))<.001,"actual windup progress clock matches real presentation release span")
				if cls=="archer":
					var n:int=0
					for node in view.stage.get_children():
						if node.has_meta("solo_arrow_event") and not node.is_queued_for_deletion():
							n+=1
							if int(node.get_meta("solo_arrow_event"))!=active:state.arrows_ok=false
					if n>1:state.arrows_ok=false
					if n==1:state.arrow_seen=true
				if not headless_only and not bool(state.windup) and float(wind.age)/float(wind.span)>.21:
					if await actual_frame(view,cls,active,style,"windup"):state.windup=true;native_windup_count+=1
		if not headless_only and not pending.is_empty():
			var item:Dictionary=pending.pop_front()
			if await actual_frame(view,cls,int(item.i),str(item.style),"impact"):images[item.style]=true;native_impact_count+=1
		elif headless_only:pending.clear()
		if class_seen.size()==3 and pending.is_empty() and state.recovered.size()==3:break
	check(class_seen.size()==3,"all three actual positive direct events "+cls+" ×"+str(rate))
	check(state.recovered.size()==3,"all three actual normal recoveries observed "+cls+" ×"+str(rate))
	check(bool(state.all_ground),"all visible actual actors stay on independent floor y358, no stretch "+cls)
	check(bool(state.arrows_ok),"no duplicate actual Archer projectile")
	if not headless_only:
		check(bool(state.windup),"native actual class windup frame "+cls)
		check(images.size()==3,"three native actual class impact frames "+cls)
		if cls=="archer":check(bool(state.arrow_seen),"native actual real arrow observed")
		else:check(bool(state.motion_seen),"native actual nonzero grounded approach/cast observed")
	await create_timer(.30 if not headless_only else .02).timeout
	view.skip();await process_frame
	check(view._ability_layer.clips.is_empty() and view._prototype_active_actor==-1,"skip clears actual clips and active approach")
	check(ground_ok(view) and Worker.digest(raw)==result_hash,"grounded restored pose and immutable raw result")
	view.queue_free();await process_frame
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ready="):ready_path=arg.trim_prefix("--ready=")
		if arg.begins_with("--recording="):recorder_path=arg.trim_prefix("--recording=")
		if arg.begins_with("--proof-dir="):proof_dir=arg.trim_prefix("--proof-dir=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
		if arg=="--headless-only":headless_only=true
	if source_sha.is_empty() or (not headless_only and (DisplayServer.get_name()=="headless" or ready_path.is_empty() or recorder_path.is_empty() or proof_dir.is_empty())):printerr("Exact source SHA + native recorder or headless flag required");quit(2);return
	root.borderless=not headless_only;root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.save_path="user://native_grounded_all15_isolated.save"
	var initial_rng:int=game.rng.state
	Painterly.prepare()
	check(Painterly.STYLES.size()==15 and Choreography.PROFILES.size()==15,"15 distinct class presentation profiles")
	for i in CLASSES.size():
		var raw:Dictionary=fixture(CLASSES[i],i)
		check(raw.get("ok",false),"actual canonical raw fixture "+CLASSES[i]);raw_results.append(raw)
		print("GROUNDED_ALL15_RAW_FIXTURE ",CLASSES[i]," hash=",Worker.digest(raw)," events=",raw.get("events",[]).size())
	var shell:=VBoxContainer.new();shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shell.add_theme_constant_override("separation",0);root.add_child(shell)
	var bar:=PanelContainer.new();bar.custom_minimum_size.y=58;shell.add_child(bar)
	var skin:=StyleBoxFlat.new();skin.bg_color=Color("141f28");skin.border_color=Color("5a6c76");skin.border_width_bottom=1;skin.content_margin_left=22;skin.content_margin_right=22;bar.add_theme_stylebox_override("panel",skin)
	var h:=HBoxContainer.new();bar.add_child(h)
	heading=Label.new();heading.add_theme_font_override("font",Art.battle_font());heading.add_theme_font_size_override("font_size",27);heading.add_theme_color_override("font_color",Color("e8d1a0"));heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;heading.text="Рубеж · живописные умения · фактические события";h.add_child(heading)
	progress_label=Label.new();progress_label.add_theme_font_override("font",Art.battle_font());progress_label.add_theme_font_size_override("font_size",19);progress_label.add_theme_color_override("font_color",Color("c3d6e0"));progress_label.text="QA · 0/15";h.add_child(progress_label)
	await process_frame
	if not headless_only:
		await RenderingServer.frame_post_draw
		if not marker(ready_path):quit(2);return
		var limit:int=Time.get_ticks_msec()+15000
		while not FileAccess.file_exists(recorder_path) and Time.get_ticks_msec()<limit:await process_frame
		if not FileAccess.file_exists(recorder_path):quit(2);return
	video_start=Time.get_ticks_msec()
	for rate in ([8.0,16.0] if headless_only else [1.0]):
		for i in CLASSES.size():await replay_class(shell,raw_results[i],CLASSES[i],rate)
	check(visible_styles.size()==(30 if headless_only else 15),"all 15 actual direct styles per requested replay speed")
	check(game.rng.state==initial_rng,"visual-only Game RNG unchanged")
	check(Painterly._stamps.size()==4 and Painterly._anchors.size()<=96 and Painterly._contact_images.size()<=8,"bounded painterly caches")
	print("GROUNDED_ALL15_STATUS ",actual_statuses.keys()," PASSIVES ",actual_passives.keys())
	print("GROUNDED_ALL15_SHOWCASE ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," style_speed_pairs=",visible_styles.size()," native_windups=",native_windup_count," native_impacts=",native_impact_count," source=",source_sha," save_enabled=",game.save_enabled)
	quit(0 if failures==0 else 1)
