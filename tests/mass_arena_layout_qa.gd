extends SceneTree
# Actual 60-actor Combat snapshots in the real renderer, no result fixtures
# masquerading as gameplay. Optional full UI reconstruction uses the actual
# Game manual mirror/nonce with an explicitly detached Combat session.
const View=preload("res://scripts/battle_view.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Memory=preload("res://scripts/mass_camera_memory.gd")
const MassPresentation=preload("res://scripts/mass_actor_presentation.gd")
const Guild=preload("res://scripts/guilds.gd")
const Bridge=preload("res://scripts/ui_battle_metrics_bridge.gd")
var checks:int=0
var failures:int=0

func _initialize()->void:_run.call_deferred()
func _check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)

func _rng(seed:int)->RandomNumberGenerator:
	var r=RandomNumberGenerator.new();r.seed=seed;return r

func _team(side:int,seed:int)->Array:
	var rng=_rng(seed)
	var a:Array=[]
	var classes=["warrior","assassin","mage","berserker","archer"]
	for i in 30:
		var actor=Economy.init_player({"id":"qa_unit_%d_%d"%[side,i],"nick":"Страж %d/%02d"%[side,i+1],"class_id":classes[i%classes.size()],"level":30,"avatar":i%4},"f2p",rng)
		for slot in Economy.SLOTS:actor.equipment[slot]=Economy.generate_item(30,[0,30,55,15,0,0],rng,"QA",slot,actor.class_id)
		a.append(Worker.project_actor(actor))
	return a

func _session(left:Array,right:Array,seed:int)->Dictionary:
	return Combat.begin_battle(left,right,_rng(seed),left.map(func(a):return str(a["id"])),true)

func _body_rect(team:Control,id:int)->Rect2:
	var s:float=float(team.sizes[id]);var p:Vector2=team.positions[id]
	return Rect2(p-Vector2(s*.5,s),Vector2(s,s))

func _geometry(team:Control,source:Array)->void:
	_check(team.mass_mode and team.arena_dimensions()==Vector2(1920,1080),"large real 30×30 tactical world")
	_check(team.rows.size()==60 and team.bodies.size()==60,"all 60 actual indexed sprites")
	_check(team._mass_hud.visible and team._mass_hud.summary_only,"fixed summary independent of world")
	var labels={}
	var positions={}
	var plate_overlaps=0
	var sprite_overlaps=0
	var label_body_overlaps=0
	var bounds=Rect2(Vector2.ZERO,team.arena_dimensions())
	for row in source:
		var id:int=row["index"]
		var actual:Dictionary=team.rows[id]
		var rect:Rect2=team.mass_nameplate_rect(id)
		var body:Rect2=_body_rect(team,id)
		_check(actual["id"]==row["id"] and actual["formation_row"]==row["formation_row"] and actual["formation_col"]==row["formation_col"],"actual actor identity and formation preserved")
		var fields:Dictionary=team.mass_nameplate_fields(id)
		_check(fields["nick"]==row["nick"] and fields["detail"]=="ур. %s · ГС %s"%[row["level"],row["gear_score"]] and fields["hp"]=="%s/%s HP"%[row["hp"],row["max_hp"]],"complete exact per-actor nameplate fields")
		_check(bounds.encloses(rect) and bounds.encloses(body) and rect.end.y<body.position.y,"plate cleanly above actual full body, bounded in arena")
		var stat:Dictionary=team.mass_stats_layout(id)
		_check(float(stat.get("render_width",9999.0))<=rect.size.x-4.0 and str(stat.get("text","")).contains("%s/%s"%[row["hp"],row["max_hp"]]),"two-line exact numeric stats fit without lowering font height or ellipsis")
		_check(not positions.has(team.positions[id]) and float(team.sizes[id])>=88.0,"unique enlarged source sprite, not halved")
		positions[team.positions[id]]=true
		for other in labels:
			if rect.intersects(labels[other]):plate_overlaps+=1
			if body.intersects(_body_rect(team,other)):sprite_overlaps+=1
			if rect.intersects(_body_rect(team,other)) or body.intersects(labels[other]):label_body_overlaps+=1
		labels[id]=rect
		var side:int=row["side"]
		var logical_x:float=team.positions[id].x if side==0 else team.arena_dimensions().x-team.positions[id].x
		_check(absf(logical_x-[780.0,490.0,200.0][row["formation_row"]])<85.0,"actual rank 0 faces opposite side")
	_check(plate_overlaps==0 and sprite_overlaps==0 and label_body_overlaps==0,"no overlap among sixty nameplates or other body bounds")
	print("MASS GEOMETRY labels=",labels.size()," plate_overlap=",plate_overlaps," body_overlap=",sprite_overlaps," label_body_overlap=",label_body_overlaps)

func _fit(team:Control,view_size:Vector2)->void:
	team.size=view_size
	team.set_zoom(1.0)
	var screen=Rect2(Vector2.ZERO,view_size)
	var top_end:float=team._mass_hud.position.y+48.0*team._mass_hud.scale.y
	var footer_top:float=team._mass_hud.position.y+(team._mass_hud.summary_height-51.0)*team._mass_hud.scale.y
	var all_visible=true
	for id in team.rows:
		var plate:Rect2=team.mass_nameplate_rect(id)
		var body:Rect2=_body_rect(team,int(id))
		var pt=Rect2(team.stage.position+plate.position*team.stage.scale,plate.size*team.stage.scale)
		var b=Rect2(team.stage.position+body.position*team.stage.scale,body.size*team.stage.scale)
		if not screen.encloses(pt) or not screen.encloses(b) or pt.position.y<top_end-.1 or b.end.y>footer_top+.1:
			all_visible=false
	_check(all_visible,"fit all actor labels/body silhouettes without HUD clipping at "+str(view_size))
	_check(is_equal_approx(team.stage.scale.x,team.stage.scale.y),"preserve aspect without stretching sprites")
	_check(team.camera_state()["focus"]==team.arena_dimensions()*.5,"fit recenters complete field")

func _camera_and_select(team:Control,snapshot:Dictionary)->void:
	team.set_zoom(1.0)
	var anchor:Vector2=team.size*Vector2(.52,.48)
	var original:Vector2=(anchor-team.stage.position)/team.stage.scale
	var fixed_hud:Vector2=team._mass_hud.position
	var fixed_size:Vector2=team._mass_hud.scale
	team.zoom_at(1.85,anchor)
	_check(((anchor-team.stage.position)/team.stage.scale).distance_to(original)<.01,"pointer-anchored zoom inside bounds")
	team.pan_camera(Vector2(-100000,100000))
	var half:Vector2=team.arena_dimensions()/(2.0*team.zoom_level)
	_check(team.camera_state()["focus"].distance_to(Vector2(team.arena_dimensions().x-half.x,half.y))<.01,"pan clamps to actual world edge")
	_check(team._mass_hud.position==fixed_hud and team._mass_hud.scale==fixed_size,"HUD remains fixed under zoom and pan")
	var legal:Array=snapshot["choice"]["targets"]
	_check(not legal.is_empty(),"actual legal targets from real engine")
	if legal.is_empty():return
	var id:int=legal[0]["index"]
	var rect:Rect2=team.mass_nameplate_rect(id)
	team.set_zoom(2.15,rect.get_center())
	var choice_events:Array=[]
	team.target_selected.connect(func(target:int):choice_events.append(target))
	var screen_pos:Vector2=team.stage.position+rect.get_center()*team.stage.scale
	var click=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT;click.pressed=true;click.position=screen_pos
	team._gui_input(click)
	_check(team.target_index==id and choice_events==[id],"click exact legal nameplate through live camera transform")
	for row in snapshot["units"]:
		if row["index"] in team._valid_targets:continue
		var illegal:Rect2=team.mass_nameplate_rect(row["index"])
		team.set_zoom(2.15,illegal.get_center())
		click.position=team.stage.position+illegal.get_center()*team.stage.scale
		team._gui_input(click)
		_check(choice_events==[id] and team.target_index==id,"illegal actor nameplate cannot bypass actual allowed target list")
		break
	click.button_index=MOUSE_BUTTON_RIGHT
	team._gui_input(click)
	_check(team.zoom_level==1.0 and team.camera_state()["focus"]==team.arena_dimensions()*.5,"right mouse restores complete arena")

func _frames()->void:
	for i in 3:await process_frame

func _live_presentation(game:Node)->void:
	# Explicit real Game world, independent/detached true Combat preview only.
	# Prefer real VIP and guild members to exercise positive and absent cases.
	# A freshly initialized world has not yet spent virtual currency. Create
	# a positive VIP in this isolated NPC fixture using the real Economy
	# operation, never setting VIP or donated fields by hand.
	var funded:Dictionary={}
	for a in game.npcs:
		if int(a.get("budget",0))>=299:funded=a;break
	_check(not funded.is_empty(),"real NPC with virtual budget for VIP QA")
	if not funded.is_empty():
		var purchase:Dictionary=Economy.buy_crystals(funded,"mini",1)
		_check(purchase.get("ok",false) and purchase.get("virtual_only",false) and int(funded.get("vip",0))>0,"real virtual-only purchase yields genuine VIP tier")
	var chosen:Array=[game.player];var ids:Dictionary={str(game.player["id"]):true}
	for a in game.npcs:
		if int(a.get("vip",0))>0 and not ids.has(a["id"]) and chosen.size()<8:
			chosen.append(a);ids[a["id"]]=true
	for a in game.npcs:
		if not Guild.guild_of(game,a).is_empty() and not ids.has(a["id"]) and chosen.size()<30:
			chosen.append(a);ids[a["id"]]=true
	for a in game.npcs:
		if chosen.size()>=60:break
		if not ids.has(a["id"]):chosen.append(a);ids[a["id"]]=true
	_check(chosen.size()==60,"60 distinct persistent Game actors selected for presentation QA")
	if chosen.size()!=60:return
	var projected:Array=chosen.map(func(a):return Worker.project_actor(a))
	var session:Dictionary=Combat.begin_battle(projected.slice(0,30),projected.slice(30,60),_rng(9881),[str(chosen[0]["id"])],true)
	var snap:Dictionary=Combat.battle_snapshot(session)
	_check(snap.get("ok",false) and snap.get("units",[]).size()==60,"actual indexed Game actor Combat snapshot")
	if not snap.get("ok",false):return
	var snapshot_hash:String=Worker.digest(snap)
	var game_hash:String=Worker.digest([chosen,game.guilds,game.rng.state,game.time_min])
	var metadata:Dictionary=MassPresentation.build(game,snap["initial_units"])
	var verified_vip:int=0;var verified_guild:int=0;var verified_league:int=0
	for row in snap["initial_units"]:
		var a:Dictionary=game.get_actor(str(row["id"]));var actual:Dictionary=metadata.get(row["id"],{})
		var guild:Dictionary=Guild.guild_of(game,a)
		if int(a.get("vip",0))>0:
			_check(actual.get("vip")==a["vip"] and actual.get("vip_color")==Color(Economy.vip_benefits(a["vip"])["nick_color"]),"exact genuine VIP tier and established color "+str(row["id"]))
			verified_vip+=1
		else:_check(not actual.has("vip"),"no invented VIP badge")
		if not guild.is_empty():
			_check(actual.get("guild_id")==guild["id"] and actual.get("guild_name")==guild["name"] and actual.get("guild_rank")==Guild.rank_name(a["guild_rank"]),"exact live guild membership and role "+str(row["id"]))
			verified_guild+=1
		else:_check(not actual.has("guild_id") and not actual.has("guild_crest"),"no invented guild crest")
		if a.get("rating") is int:
			_check(actual.get("rating")==a["rating"] and actual.get("league")==game.league(a["rating"]),"exact live arena league and rating")
			verified_league+=1
	var wrong:Dictionary=snap["initial_units"][0].duplicate(true);wrong["class_id"]="no_real_class"
	_check(MassPresentation.build(game,[wrong,{"id":"missing-actor-qa","class_id":"warrior"}]).is_empty(),"unknown/mismatched actor cannot acquire a fake emblem")
	_check(verified_vip>0 and verified_guild>0 and verified_league==60,"actual positive VIP, guild, and rank coverage")
	var view=View.new();root.add_child(view);view.size=Vector2(1920,1080)
	view.set_actor_presentation(metadata);view.show_snapshot(snap,"qa-live-presentation")
	await _frames()
	var field:Control=view.team_view
	var actual_rows_hash:String=Worker.digest(field.rows)
	_check(field.actor_presentation(0)==metadata.get(str(field.rows[0]["id"]),{}),"annotation is a separate indexed presentation map")
	var compact:Rect2=field.mass_nameplate_rect(0)
	view.set_mass_nameplates_detailed(true);await _frames()
	_check(field.mass_nameplate_rect(0).size.y>compact.size.y,"detail mode expands only the text region")
	_check(Worker.digest(field.rows)==actual_rows_hash,"nameplate toggle preserves canonical rows")
	var metric:Dictionary=field.mass_text_metrics()
	_check(int(metric["nick_px"])>=17 and int(metric["stats_px"])>=13,"logical font sizes derived from measured screen transform, not tiny fit shrink")
	for size in [Vector2(1280,720),Vector2(1920,1080),Vector2(2560,1440)]:_fit(field,size)
	view.set_mass_nameplates_detailed(false)
	_fit(field,Vector2(1920,1080));field.set_zoom(1.7,Vector2(760,550))
	var idx:int=0
	# Use a genuinely visible center actor after zoom to exercise transformed
	# hover rather than assigning hover_index by hand.
	for id in field.rows:
		var center:Vector2=field.stage.position+field.mass_nameplate_rect(id).get_center()*field.stage.scale
		if Rect2(Vector2(50,80),field.size-Vector2(100,160)).has_point(center):idx=id;break
	var move=InputEventMouseMotion.new();move.position=field.stage.position+field.mass_nameplate_rect(idx).get_center()*field.stage.scale
	field._gui_input(move)
	_check(field.hover_index==idx and field.tooltip_text.contains(str(field.rows[idx]["nick"])) and field.tooltip_text.contains("HP %d/%d"%[field.rows[idx]["hp"],field.rows[idx]["max_hp"]]),"zoomed nameplate hover shows actual full nick and HP")
	if not field.actor_presentation(idx).is_empty():_check(field.tooltip_text.contains("сейчас"),"hover identifies current world metadata, not historical replay rank")
	field.set_zoom(1.0);_check(field.camera_state()["zoom"]==1.0,"return from close to whole arena")
	var dock:=VBoxContainer.new();root.add_child(dock);var row:=HBoxContainer.new();dock.add_child(row)
	var meter:Control=Bridge.make_dock(row,dock,snap,true)
	_check(is_instance_valid(meter) and Bridge.present_snapshot(meter,snap),"actual live snapshot meter attached")
	if is_instance_valid(meter):
		var meter_before:Dictionary=meter.meter_snapshot()
		meter.set_mass_compact(true)
		_check(meter._toggle.text=="Все 60" and meter._mode_label.get_parent()==meter._root,"compact dock shows actual roster and untruncated canonical clock")
		meter.set_expanded(true)
		_check(meter.get_parent()==dock and meter._mode_label.get_parent()==meter._options,"all actors expands without replacing actual meter")
		meter.set_expanded(false);meter.visible=false;meter.visible=true
		_check(meter.get_parent()==row and meter.meter_snapshot()==meter_before,"meter compact/expand/hide preserves displayed prefix")
		var smaller:Dictionary=Combat.battle_snapshot(Combat.begin_battle(projected.slice(0,5),projected.slice(30,35),_rng(9882),[str(chosen[0]["id"])],true))
		var small_meter:Control=Bridge.make_dock(row,dock,smaller,true)
		if is_instance_valid(small_meter):
			small_meter.set_mass_compact(true);_check(small_meter._toggle.text=="Все 10","roster button derives actual count, not hardcoded 60")
		else:_check(false,"actual smaller roster meter")
	_check(Worker.digest(snap)==snapshot_hash and Worker.digest([chosen,game.guilds,game.rng.state,game.time_min])==game_hash,"metadata, geometry, hover and meter do not mutate actual snapshot, actors, guilds, RNG or world clock")
	print("MASS PRESENTATION VERIFIED vip=",verified_vip," guild=",verified_guild," league=",verified_league)
	view.queue_free();dock.queue_free();await _frames()

func _actual_ui(left:Array,right:Array)->void:
	# Bounded opt-in: actual main.tscn and persisted-in-memory manual mirror.
	# The detached test session is never a real guild reward/reservation.
	var game=root.get_node("Game")
	game.set_process(false);game.save_enabled=false
	game.save_path="user://mass_camera_qa_%d.save"%OS.get_process_id()
	_check(game.create_character("QA арена",0,"warrior","QA","f2p",5193781).get("ok",false),"real UI world isolated")
	await _live_presentation(game)
	var ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui);await _frames()
	var session=_session(left,right,8971)
	game._set_manual_pending({"kind":"guild_mass_war","title":"QA реальный снимок Combat"},session)
	var snap=game.manual_state()
	_check(snap.get("waiting",false) and snap.get("units",[]).size()==60,"actual Game manual mirror with real nonce")
	ui._on_manual(snap);await _frames()
	var visual:Control=ui.manual_ui.visual
	_check(is_instance_valid(visual) and is_instance_valid(visual.team_view) and visual.team_view.mass_mode,"live UI manual scene instantiates real mass renderer")
	if not is_instance_valid(visual) or not is_instance_valid(visual.team_view):
		ui.queue_free();return
	visual.team_view.set_zoom(1.85,Vector2(720,580))
	visual.team_view.pan_camera(Vector2(90,45))
	var camera:Dictionary=visual.tactical_camera_state()
	var old_id:int=visual.get_instance_id()
	ui._render_center(true);await _frames()
	visual=ui.manual_ui.visual
	_check(visual.get_instance_id()!=old_id and visual.tactical_camera_state()==camera,"actual UI reconstruct retains same camera, even same snapshot")
	var legal:Dictionary=Combat.battle_choice(session)
	var step=Combat.battle_step(session,int(legal["recommended_target"]),str(legal["recommended_skill"]))
	_check(step.get("ok",false) and not session.get("finished",false),"actual next manual Combat step")
	if not session.get("finished",false):
		ui._on_manual(game.manual_state());await _frames()
		_check(ui.manual_ui.visual.tactical_camera_state()==camera,"real next step, same job/nonce and exact prefix, camera persists")
	# New actual legacy manual nonce, same roster and seed: cannot reuse camera.
	var fresh=_session(left,right,8971)
	game._set_manual_pending({"kind":"guild_mass_war","title":"QA реальный снимок Combat"},fresh)
	ui._on_manual(game.manual_state());await _frames()
	_check(ui.manual_ui.visual.tactical_camera_state()["zoom"]==1.0,"actual new session nonce resets to whole field")
	game.manual_pending.clear() # detached fixture cleanup only, no production save
	ui.queue_free();await _frames()

func _run()->void:
	var left=_team(0,121)
	var right=_team(1,122)
	var session=_session(left,right,8911)
	var initial:Dictionary=Combat.battle_snapshot(session)
	_check(initial.get("waiting",false) and initial.get("mass_mode",false) and initial.get("units",[]).size()==60,"actual deterministic 30×30 manual snapshot")
	if not initial.get("waiting",false):quit(2);return
	var source_hash=Worker.digest(initial)
	var v=View.new()
	root.add_child(v);v.size=Vector2(1920,1080)
	v.show_snapshot(initial,"detached-real-combat:1")
	var team:Control=v.team_view
	await _frames()
	_geometry(team,initial["units"])
	for resolution in [Vector2(960,476),Vector2(1366,768),Vector2(1920,1080),Vector2(1280,680)]:
		_fit(team,resolution)
	_fit(team,Vector2(1920,1080))
	team.set_mass_nameplates_detailed(true)
	_geometry(team,initial["units"])
	for resolution in [Vector2(960,476),Vector2(1280,720),Vector2(1920,1080),Vector2(2560,1440)]:_fit(team,resolution)
	team.set_mass_nameplates_detailed(false);_fit(team,Vector2(1920,1080))
	_camera_and_select(team,initial)
	_check(Worker.digest(initial)==source_hash,"camera and selection never mutate source engine snapshot")
	team.set_zoom(1.7,Vector2(850,510));var known:Dictionary=team.camera_state()
	var memory=Memory.new()
	_check(memory.advance(initial,"actual-session-a").is_empty(),"new session has no carried prior camera")
	memory.remember(known)
	_check(memory.advance(initial,"actual-session-a")==known,"same exact source repeats safely")
	var choice:Dictionary=Combat.battle_choice(session)
	var stepped=Combat.battle_step(session,int(choice["recommended_target"]),str(choice["recommended_skill"]))
	_check(stepped.get("ok",false),"actual legal manual decision")
	var next=Combat.battle_snapshot(session)
	_check(next["events"].size()>=initial["events"].size() and memory.advance(next,"actual-session-a")==known,"actual longer event prefix keeps camera")
	v.show_snapshot(next,"detached-real-combat:1")
	team=v.team_view
	_check(team.camera_state()==known,"BattleView rebuilt child retains true source camera")
	var changed=next.duplicate(true)
	if not changed["events"].is_empty():
		changed["events"][0]["text"]="adversarial altered history"
		_check(memory.advance(changed,"actual-session-a").is_empty(),"changed prior event prefix invalidates camera carry")
	var fresh=Combat.battle_snapshot(_session(left,right,8911))
	v.show_snapshot(fresh,"detached-real-combat:2")
	_check(v.team_view.camera_state()["zoom"]==1.0,"new encounter resets even identical roster/seed")
	# Real automatic result and the exact existing replay-row path, no fabricated HP.
	var result=Combat.team_fight(left,right,_rng(321),true)
	_check(result.get("ok",false) and result.get("mass_mode",false) and not result.get("events",[]).is_empty(),"actual complete 60 combat result")
	v.play(result);team=v.team_view
	for e in result["events"].slice(0,mini(6,result["events"].size())):
		team._update_rows(e["units"],true)
		for r in e["units"]:
			var id:int=r["index"]
			_check(team.rows[id]["hp"]==r["hp"] and team.mass_nameplate_fields(id)["hp"]=="%s/%s HP"%[r["hp"],r["max_hp"]],"exact actual replay HP/label")
	team.skip()
	_check(team.complete and team._mass_hud.get_child_count()==1,"real result card fixed instead of hidden by tactical camera")
	for r in result["units"]:
		_check(team.rows[r["index"]]["hp"]==r["hp"] and team.rows[r["index"]]["id"]==r["id"],"unchanged actual result row")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			if DisplayServer.get_name()=="headless":print("MASS VIEWPORT CAPTURE SKIP: dummy renderer")
			else:
				root.size=Vector2i(1920,1080);v.size=Vector2(1920,1080)
				v.show_snapshot(initial,"detached-real-combat:capture");await _frames()
				await RenderingServer.frame_post_draw
				var img=root.get_texture().get_image()
				_check(not img.is_empty() and img.get_size()==Vector2i(1920,1080),"actual full 1920×1080 Godot viewport")
				if not img.is_empty():_check(img.save_png(arg.trim_prefix("--capture="))==OK,"unmodified actual renderer screenshot")
	v.queue_free();await _frames()
	if "--actual-ui" in OS.get_cmdline_user_args():await _actual_ui(left,right)
	print("MASS ARENA LAYOUT QA checks=",checks," failures=",failures)
	quit(failures)
