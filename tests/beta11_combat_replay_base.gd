extends SceneTree
## Single live-renderer acceptance path on an isolated QA world. Standard
## GameVisualQA 30x30 fixture + unmodified real Game/Combat/UI replay. The
## world is prepared for testing, not represented as a natural ladder result.
## No production save, fake actor/events, force step, visual tier override,
## screenshot compositing, or hidden terminal/future numbers.
const Art=preload("res://scripts/art.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const TeamArcher=preload("res://scripts/team_archer_release.gd")
const ArenaFloor=preload("res://scripts/arena_floor_projection.gd")
const Presentation=preload("res://scripts/ability_event_presentation.gd")
const MeterObserver=preload("res://tests/beta11_meter_impact_observer.gd")
const SmallReplay=preload("res://tests/beta6_choreography_acceptance.gd")
var full_path:String=""
var release_path:String=""
var duel_path:String=""
var source_sha:String=""
var offscreen_window:bool=false
var focus_pve:bool=false
var errors:Array[String]=[]

func _initialize()->void:_run.call_deferred()
func _check(ok:bool,message:String)->void:
	if not ok:
		errors.append(message);printerr("SOLO_VISUAL_FAIL ",message)

func _frames(n:int=2)->void:
	for _i in range(n):await process_frame

func _snapshot(path:String)->bool:
	var image:Image=root.get_texture().get_image()
	if image==null or image.is_empty() or image.get_size()!=Vector2i(1920,1080):return false
	if image.save_png(path)!=OK:return false
	print("SOLO_VISUAL_NATIVE_FRAME path=",path," size=",image.get_size()," renderer=",RenderingServer.get_video_adapter_name()," sha=",source_sha)
	return true

func _inspect_field(arena:TeamBattleView)->void:
	var rects:Array[Rect2]=[]
	var misses:int=0;var overlaps:int=0;var clipped:int=0
	var roles:int=0;var vips:int=0;var leagues:int=0
	for id in arena.rows:
		var r:Dictionary=arena.rows[id]
		var rect:Rect2=arena.mass_nameplate_rect(id)
		for other in rects:
			if rect.intersects(other):overlaps+=1
		rects.append(rect)
		var p:Vector2=arena.positions[id]
		var sprite:Sprite2D=arena.bodies[id].get_node("BaseSprite")
		var shadow:Node2D=arena.bodies[id].get_node_or_null("GroundContactShadow") as Node2D
		if not arena.ground_contains(p) or Grounded.planted_error(sprite)>.05 or float(sprite.get_meta("foot_alpha",0.0))<.42 or not is_instance_valid(shadow) or shadow.get_parent()!=arena.bodies[id] or shadow.position.distance_to(sprite.transform*Vector2(sprite.get_meta("foot_offset",Vector2.ZERO))+Vector2(0,.8))>.08:misses+=1
		var text:Dictionary=arena.mass_stats_layout(id)
		var fields:Dictionary=arena.mass_nameplate_fields(id)
		if fields.get("nick")!=r.get("nick") or fields.get("detail")!="ур. %s · ГС %s"%[r["level"],r["gear_score"]] or fields.get("hp")!="%s/%s HP"%[r["hp"],r["max_hp"]] or float(text.get("render_width",9999.0))>rect.size.x-4 or not str(text.get("text","")).contains("%s/%s"%[r["hp"],r["max_hp"]]):clipped+=1
		var meta:Dictionary=arena.actor_presentation(id)
		if meta.has("guild_rank_id"):roles+=1
		if meta.has("vip"):vips+=1
		if meta.has("league_index"):leagues+=1
	var m:Dictionary=arena.mass_text_metrics()
	_check(arena.rows.size()==60 and rects.size()==60 and misses==0,"all 60 actual actor floor/sole attachments")
	_check(overlaps==0 and clipped==0,"zero overlapping nameplates and exact complete HP/GS/level strings")
	_check(int(m["nick_px"])>=17 and int(m["stats_px"])>=13,"readable measured logical nameplate font sizes")
	_check(roles>0 and leagues>0 and vips>0,"actual guild rank, PvP rank and VIP metadata in fixture")
	print("SOLO_VISUAL_LAYOUT roster=",arena.rows.size()," overlaps=",overlaps," floor_errors=",misses," clipped=",clipped," metrics=",m," roles=",roles," league=",leagues," vip=",vips)

# Independent accumulation from only the exact visibly consumed engine
# prefix, never reading result totals or future scoreboard before terminal.
func _inspect_prefix(arena:TeamBattleView,actual:Array)->bool:
	var shown:int=arena.event_ndx
	if shown<1 or shown>=actual.size() or arena._preview_meter.consumed!=shown:return false
	var damage:Array[int]=[0,0];var absorbed:Array[int]=[0,0];var healing:Array[int]=[0,0];var elapsed:float=0.0
	for i in range(shown):
		var ev:Dictionary=actual[i];elapsed=maxf(elapsed,float(ev["time"]))
		var side:int=int(ev["actor_side"]);var target:int=int(ev["target_side"])
		if ev["kind"] in ["attack","dot","reflect"]:damage[side]+=int(ev["damage"]);absorbed[target]+=int(ev["absorbed"])
		elif ev["kind"]=="heal":healing[side]+=int(ev["amount"])
	var meter=arena._preview_meter
	if meter.damage!=damage or meter.absorbed!=absorbed or meter.healing!=healing or not is_equal_approx(meter.initiative_elapsed,elapsed):return false
	for side in [0,1]:
		var expected:String=str(roundi(float(damage[side])/elapsed)) if elapsed>0.0 else "—"
		if meter.dps(side)!=expected:return false
	return elapsed>0.0 and damage[0]+damage[1]>0

# Exact canonical completion receipt, not a GUI marker or synthetic event.
func _pve_receipt(game:Node,id:String)->Dictionary:
	for receipt in game.activity_data.get("receipts",[]):
		if str(receipt.get("id",""))==id:return receipt.duplicate(true)
	return {}

func _isolated_slot(game:Node)->bool:
	return not game.save_enabled and game.save_path=="user://solo_visual_acceptance_only.save" and not FileAccess.file_exists(game.save_path) and not FileAccess.file_exists(game.save_path+".manual")

# A fresh level-one player fights the real first-stage pack. The level20
# mass participation fixture kills the entire 79HP pack in one hit; it
# cannot prove two meter boundaries or a surviving hit's recoil.
func _fresh_pve(qa:Variant,ui:Control,game:Node)->void:
	if not game.player.is_empty() or not _isolated_slot(game):
		_check(false,"fresh PvE isolated no-save slot");return
	var created:Dictionary=game.create_character("Странник",2,"warrior","Рубеж · визуальная проверка PvE","f2p",5193781)
	game.set_speed(0)
	if not created.get("ok",false) or int(game.player.get("level",0))!=1 or game.npcs.size()!=1000:
		_check(false,"actual fresh level-one persistent QA world");return
	await _frames(3)
	await _capture_pve_motion(qa,ui,game)

# UI receives exactly the real Game completion, not a fabricated attack or
# simulated timestamp. The fresh fixture never sets attack/HP/gear.
func _capture_pve_motion(qa:Variant,ui:Control,game:Node)->void:
	ui.call("_go","dungeon")
	await _frames(2)
	var path_before:String=game.save_path
	var start_level:int=int(game.player.get("level",0))
	var ticket:Dictionary=game.player_dungeon(0,1,false)
	var settled:Dictionary=qa._qa_finish(ticket)
	var actual:Dictionary=ui.get("battle_result")
	if not settled.get("ok",false) or not actual.get("ok",false) or str(actual.get("kind",""))!="dungeon" or actual.get("initial_units",[]).size()!=2:
		_check(false,"canonical current PvE result available: "+str(settled.get("error","")));return
	var initial:Array=actual["initial_units"]
	var recorded:Array=actual["events"]
	var raw_digest:String=Worker.digest(settled)
	var job_id:String=str(ticket.get("job_id",""))
	var receipt_before:Dictionary=_pve_receipt(game,job_id)
	var receipt_hash:String=Worker.digest(receipt_before)
	var save_generation:int=int(game.get("_save_generation"));var committed_generation:int=int(game.get("_save_committed_generation"))
	var clock_before:int=int(game.activity_status().get("now_ms",-1))
	var receipt_count:int=game.activity_data.get("receipts",[]).filter(func(r):return str(r.get("id",""))==job_id).size()
	var receipt_valid:bool=receipt_count==1 and ticket.get("ok",false)==true and ticket.get("kind")=="dungeon" and not job_id.is_empty() and settled.get("canonical_job_id")==job_id and actual.get("canonical_job_id")==job_id and str(receipt_before.get("id",""))==job_id and str(receipt_before.get("kind",""))=="dungeon" and int(receipt_before.get("seq",-1))==int(ticket.get("seq",-2)) and not game.activity_data.get("jobs",{}).has(job_id) and int(receipt_before.get("end_ms",-1))==int(settled.get("ended_ms",-2)) and not str(receipt_before.get("digest","")).is_empty()
	_check(receipt_valid and Worker.digest(actual)==raw_digest and Worker.digest(game.last_battle)==raw_digest,"exact committed Game result, UI clone and canonical receipt before replay")
	var damaging:int=0;var live_hits:Dictionary={}
	var actual_rows:Dictionary=Presentation.initial_rows(actual)
	for i in recorded.size():
		var ev:Dictionary=recorded[i]
		Presentation.observe(actual_rows,ev)
		if not ev.get("kind") in ["attack","dot","reflect"] or int(ev.get("damage",0))<=0:continue
		damaging+=1
		var target:int=int(ev.get("target",-1))
		if actual_rows.has(target) and int(actual_rows[target].get("hp",0))>0:live_hits[i]=target
	_check(damaging>=2 and not live_hits.is_empty(),"actual stage has two damaging boundaries and at least one surviving target")
	print("BETA6_PVE_FIXTURE start_level=",start_level," events=",recorded.size()," damaging=",damaging," surviving_hits=",live_hits.size()," job_id=",job_id," receipt_digest=",receipt_before.get("digest",""))
	var pack_count:int=int(initial[1].get("group_size",1))
	_check(pack_count>1 and bool(initial[1].get("is_enemy",false)),"real first-stage enemy pack, not synthetic units")
	var rows:Dictionary=Presentation.initial_rows(actual);var named_player:Dictionary={}
	for i in recorded.size():
		var ev:Dictionary=recorded[i]
		var cue:Dictionary=Presentation.describe(ev,rows[ev.actor],rows[ev.target])
		if int(ev.actor)==0 and bool(cue.get("direct",false)) and Presentation.DIRECT.has(cue.get("skill")):
			named_player[i]=cue
		Presentation.observe(rows,ev)
	_check(not named_player.is_empty(),"real named direct player skills in canonical PvE")
	var deadline:int=Time.get_ticks_msec()+30000
	var phase_by_event:Dictionary={}
	var moved:float=0.0;var floor_error:float=0.0;var position_count:bool=false
	var captured:bool=false;var recovered:bool=false;var seen_event:int=-1;var slowed:bool=false
	var live_label:bool=false;var recoil:bool=false;var recoil_valid:bool=true
	var terminal_seen:bool=false;var accelerated:bool=false
	var drawn_link_error:float=INF;var rendered_motion:float=0.0
	var meter=MeterObserver.new();var meter_attached:bool=false;var motion_phases:Dictionary={}
	while Time.get_ticks_msec()<deadline:
		await process_frame
		var view:Variant=ui.get("active_battle")
		if not is_instance_valid(view):continue
		var field:TeamBattleView=view.team_view as TeamBattleView
		if not is_instance_valid(field) or not field._is_duel() or field._ground_scene!="forest":continue
		if not slowed:
			view.set_speed(.50);slowed=true
			meter_attached=meter.attach(view,ui.get("active_battle_meter"),actual)
		var pack:Array[Sprite2D]=field._pack_sprites(1)
		position_count=pack.size()==pack_count and field.bodies.size()==2
		for id in field.bodies:
			for sp in field._pack_sprites(int(id)):
				floor_error=maxf(floor_error,Grounded.planted_error(sp))
				if int(id)==0:floor_error=maxf(floor_error,0.0 if ArenaFloor.duel_corridor(field.bodies[id].position,field.arena_dimensions(),field._ground_scene) else 999.0)
		moved=maxf(moved,field.bodies[0].position.distance_to(field.positions[0]))
		var player_body:Node2D=field.bodies[0]
		var mi:int=int(player_body.get_meta("motion_event",-1))
		if mi>=0 and named_player.has(mi):
			if not motion_phases.has(mi):motion_phases[mi]=[]
			var phase:String=str(player_body.get_meta("motion_phase",""))
			if phase not in motion_phases[mi]:motion_phases[mi].append(phase)
			if player_body.position.distance_to(field.positions[0])>4:
				var anchor:Vector2=field.small_nameplate_anchor(0)
				live_label=live_label or (absf(anchor.x-player_body.position.x)<.01 and field._unit_at(player_body.position-Vector2(0,float(field.sizes[0])*.42))==0)
		for id in field.bodies:
			var body:Node2D=field.bodies[id]
			var raw:int=int(body.get_meta("recoil_event",-1))
			if raw<0:continue
			if raw>=field._preview_meter.consumed or raw>=recorded.size() or int(recorded[raw].target)!=int(id) or int(recorded[raw].get("damage",0))<=0 or int(live_hits.get(raw,-1))!=int(id):
				recoil_valid=false
			else:
				var sp:Sprite2D=body.get_node("BaseSprite")
				if Grounded.planted_error(sp)<=.05 and (absf(sp.rotation)>.004 or body.position.distance_to(field.positions[id])>.3):recoil=true
		if captured and not field._named_motion_actors.has(0) and field.bodies[0].position.distance_to(field.positions[0])<.05:recovered=true
		if is_instance_valid(field._team_visual_layer):
			for clip in field._team_visual_layer.clips:
				var index:int=int(clip.get("index",-1))
				if not named_player.has(index):continue
				if not phase_by_event.has(index):phase_by_event[index]=[]
				var phase:String=str(clip.phase)
				if not phase_by_event[index].has(phase):phase_by_event[index].append(phase)
				if captured or phase!="impact" or index>=field._preview_meter.consumed or not phase_by_event[index].has("anticipation") or not phase_by_event[index].has("windup"):continue
				# This is the committed impact frame of the same original
				# entered event. Its target/source/amount are not manufactured.
				await RenderingServer.frame_post_draw
				if is_instance_valid(field) and not field.complete and field._preview_meter.consumed>index:
					var actual_error:float=field.small_plate_render_error(0)
					var actual_travel:float=field.bodies[0].position.distance_to(field.positions[0])
					if actual_error<=.05 and actual_travel>8.0:
						drawn_link_error=actual_error;rendered_motion=actual_travel
						captured=_snapshot(duel_path);seen_event=index
				break
		# Once exact slow motion and meter boundaries have been observed,
		# finish the already-committed replay at local fast speed. This also
		# verifies the explicit UI lifecycle marker after natural completion.
		if not accelerated and captured and recovered and live_label and recoil and meter_attached and meter._checked>=2:
			accelerated=true;view.set_speed(4.0)
		if field.complete:terminal_seen=true;break
	_check(position_count,"canonical pack figure count and only two real indexed bodies")
	_check(captured and seen_event>=0,"actual PvE anticipation → strike → committed impact raw native frame")
	_check(recovered and moved>4.0 and floor_error<=.05,"actual planar advance and grounded soles through recovery")
	var current_result:Dictionary=ui.get("battle_result")
	var ui_after:Dictionary=current_result.duplicate(true)
	var held_ui:Dictionary=actual.duplicate(true)
	var marker_ok:bool=terminal_seen and ui_after.get("ui_replay_complete",false)==true
	# Ignore ONLY the observed render-complete boolean set by UI's own
	# _render_battle_result(). All events, result, rewards and IDs remain.
	ui_after.erase("ui_replay_complete")
	held_ui.erase("ui_replay_complete")
	var result_ok:bool=Worker.digest(held_ui)==raw_digest and Worker.digest(ui_after)==raw_digest and Worker.digest(settled)==raw_digest and Worker.digest(game.last_battle)==raw_digest
	var receipt_ok:bool=receipt_valid and not game.activity_data.get("jobs",{}).has(job_id) and Worker.digest(_pve_receipt(game,job_id))==receipt_hash and game.activity_data.get("receipts",[]).filter(func(r):return str(r.get("id",""))==job_id).size()==1
	var slot_ok:bool=game.save_path==path_before and _isolated_slot(game) and int(game.get("_save_generation"))==save_generation and int(game.get("_save_committed_generation"))==committed_generation and clock_before>=0 and int(game.activity_status().get("now_ms",-2))==clock_before and str(game.activity_status().get("clock_error","")).is_empty()
	_check(marker_ok and result_ok and receipt_ok and slot_ok,"canonical Game result/events/reward/receipt, only UI terminal marker, isolated save+journal unchanged")
	print("BETA6_PVE_CUSTODY terminal=",terminal_seen," ui_marker=",marker_ok," exact_result=",result_ok," exact_receipt=",receipt_ok," isolated_no_save_journal=",slot_ok)
	_check(live_label and drawn_link_error<=.05 and rendered_motion>8.0 and recoil and recoil_valid,"native rendered moving plate transform, live hit test and surviving committed damage recoil")
	_check(meter_attached and meter.finish("pve"),"same-boundary real PvE compact meter")
	print("SOLO_VISUAL_PVE event=",seen_event," phases=",phase_by_event.get(seen_event,[])," pack=",pack_count," distance=",moved," floor_error=",floor_error," recovery=",recovered)
	print("BETA6_PVE_MOTION phases=",motion_phases.get(seen_event,[])," live_name_and_hit=",live_label," damage_only_recoil=",recoil and recoil_valid)
	print("BETA6_PVE_DRAWN_PLATE error=",drawn_link_error," rendered_motion=",rendered_motion)
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--full="):full_path=arg.trim_prefix("--full=")
		if arg.begins_with("--release="):release_path=arg.trim_prefix("--release=")
		if arg.begins_with("--duel="):duel_path=arg.trim_prefix("--duel=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
		if arg=="--offscreen-window":offscreen_window=true
		if arg=="--focus-pve":focus_pve=true
	if DisplayServer.get_name()=="headless" or source_sha.length()!=40 or (duel_path.is_empty() if focus_pve else (full_path.is_empty() or release_path.is_empty())):
		printerr("SOLO_VISUAL: live renderer, exact source SHA and requested raw PNG paths required");quit(2);return
	if duel_path.is_empty():duel_path=full_path.get_base_dir().path_join("beta6-solo-pve.png")
	# Native GPU viewport only; never screenshot the user's desktop. Optional
	# non-focus offscreen position affects this QA window exclusively, not
	# display resolution or foreground applications. Fail rather than forcing
	# a clamped fullscreen/foreground window onto the user's active desktop.
	root.unfocusable=true;root.borderless=true;root.size=Vector2i(1920,1080)
	if offscreen_window:
		var right_edge:int=0
		for i in DisplayServer.get_screen_count():
			right_edge=maxi(right_edge,DisplayServer.screen_get_position(i).x+DisplayServer.screen_get_size(i).x)
		root.position=Vector2i(right_edge+64,0)
		await _frames(2)
		if root.position.x<right_edge or root.size!=Vector2i(1920,1080):
			printerr("SOLO_VISUAL: window manager did not preserve requested offscreen 1920x1080 QA window")
			quit(3);return
	else:root.position=Vector2i.ZERO
	print("SOLO_VISUAL_QA_WINDOW unfocusable=",root.unfocusable," offscreen=",offscreen_window," pos=",root.position," size=",root.size)
	var game:Node=root.get_node("Game")
	game.save_enabled=false;game.activity_worker_count=1;game.save_path="user://solo_visual_acceptance_only.save"
	if change_scene_to_file("res://scenes/main.tscn")!=OK:
		printerr("SOLO_VISUAL: main scene load failed");quit(2);return
	await _frames(5)
	var ui:Control=current_scene
	var qa=load("res://scripts/game_visual_qa.gd").new(game)
	await _fresh_pve(qa,ui,game)
	if focus_pve:
		# One additional actual small renderer frame on real actors of this
		# same world verifies the exact detached-plate 1v1 regression.
		var old_view:Variant=ui.get("active_battle")
		if is_instance_valid(old_view):old_view.skip()
		var duel_ok:bool=await SmallReplay.focused_duel(self,game,duel_path.get_base_dir())
		_check(duel_ok,"actual native 1v1 moving plate transform and grounded motion")
		print("BETA6_PVE_FOCUS passed=",errors.is_empty()," errors=",errors.size()," source=",source_sha)
		quit(0 if errors.is_empty() else 1);return
	if not errors.is_empty() or not _isolated_slot(game):
		quit(1);return
	# Full future gate only: reset the verified never-saved private fixture
	# before creating the separate existing mass world. Focus mode never
	# executes this reset or the mass/gear/UI work.
	game.reset_game(game.server_name)
	if not game.player.is_empty() or not _isolated_slot(game):
		_check(false,"fresh separate mass world after isolated disposable PvE fixture");quit(1);return
	await _frames(3)
	await qa.run("mass") # existing actual canonical QA world / guild battle
	var result:Dictionary=ui.get("battle_result")
	if not result.get("ok",false) or not result.get("mass_mode",false) or result.get("initial_units",[]).size()!=60:
		printerr("SOLO_VISUAL: actual canonical 30x30 fixture unavailable ",result.get("error",""));quit(1);return
	var actual:Array=result["events"];var hash_before:String=Worker.digest(actual);var formation_before:String=Worker.digest(result["initial_units"])
	var ids:Dictionary={};var sides:Array[int]=[0,0];var eligible:int=0
	for row in result["initial_units"]:
		ids[row["id"]]=true;sides[int(row["side"])]+=1
		if row.get("class_id")=="archer" and Art.has_pose(row,"attack",int(row["avatar"])):eligible+=1
	_check(ids.size()==60 and sides==[30,30],"canonical distinct IDs and exact opposing 30x30 roster")
	_check(not actual.is_empty() and eligible>0,"actual roster has owner art Archer and detailed engine log")
	var deadline:int=Time.get_ticks_msec()+120000
	var found_full:bool=false;var found_release:bool=false
	var drawn:Dictionary={};var arena:TeamBattleView
	var slowed:bool=false;var found_cast:bool=false;var found_tether:bool=false;var max_shafts:int=0
	var motion_floor:float=0.0;var motion_ground:bool=true;var plate_homes:Dictionary={}
	var mass_meter=MeterObserver.new();var mass_meter_attached:bool=false
	while Time.get_ticks_msec()<deadline:
		await process_frame
		var view:Variant=ui.get("active_battle")
		if not is_instance_valid(view):continue
		arena=view.team_view as TeamBattleView
		if not is_instance_valid(arena) or not arena.mass_mode or arena.rows.size()!=60:continue
		if arena.complete:break
		if not slowed:
			# Test-only local slow replay makes the exact real draw/release
			# observable on software renderer; never changes game/world time.
			view.set_speed(.50);slowed=true
			mass_meter_attached=mass_meter.attach(view,ui.get("active_battle_meter"),result)
			for id in arena.rows:plate_homes[id]=arena.mass_nameplate_rect(id)
		var shafts:int=0;var live_tether:bool=false
		for node in arena._effects:
			if is_instance_valid(node) and not node.is_queued_for_deletion() and node.has_meta("team_archer_event") and node.visible:shafts+=1
		max_shafts=maxi(max_shafts,shafts)
		for id in arena.rows:
			var body:Node2D=arena.bodies[id];var sp:Sprite2D=body.get_node("BaseSprite")
			motion_floor=maxf(motion_floor,Grounded.planted_error(sp))
			motion_ground=motion_ground and arena.ground_contains(body.position)
			var tether:Dictionary=arena.mass_nameplate_tether(int(id))
			if not tether.is_empty():
				live_tether=live_tether or (arena.mass_nameplate_rect(id)==plate_homes[id] and Vector2(tether.to).distance_to(body.position-Vector2(0,float(arena.sizes[id])+2))<.05)
		found_tether=found_tether or live_tether
		if not found_cast and is_instance_valid(arena._team_visual_layer):
			for clip in arena._team_visual_layer.clips:
				var ix:int=int(clip.index)
				if clip.phase!="windup" or not str(clip.cue.style) in ["arcane_orb","arcane_bolt","fire_wave"] or bool(clip.arrow) or ix<0 or ix>=arena._preview_meter.consumed or ix>=actual.size() or actual[ix].skill!=clip.cue.skill:continue
				await RenderingServer.frame_post_draw
				if not arena.complete and is_instance_valid(arena._team_visual_layer) and arena._team_visual_layer.clips.any(func(c):return int(c.index)==ix and c.phase=="windup"):
					found_cast=_snapshot(full_path.get_base_dir().path_join("beta6-mass-caster.png"))
				break
		if not found_full and live_tether and arena.event_ndx>=mini(24,maxi(3,actual.size()/5)) and _inspect_prefix(arena,actual):
			_inspect_field(arena)
			await RenderingServer.frame_post_draw
			_check(_inspect_prefix(arena,actual),"exact shown mass DPS/damage/heal/absorption prefix")
			found_full=_snapshot(full_path)
			_check(found_full,"raw native full 1920x1080 replay frame")
		for actor in arena._archer_shots:
			var shot:Dictionary=arena._archer_shots[actor]
			var raw_index:int=int(shot.get("event",-1))
			if raw_index<0 or raw_index>=arena._preview_meter.consumed or raw_index>=actual.size() or not arena.rows.has(actor):continue
			var row:Dictionary=arena.rows[actor];var event:Dictionary=actual[raw_index]
			if row.get("class_id")!="archer" or not TeamArcher.ARCHER_SKILLS.has(event.get("skill")) or event.get("actor")!=actor or int(shot.get("target",-1))!=int(event["target"]):continue
			var sprite:Sprite2D=arena.bodies[actor].get_node("BaseSprite")
			var size:int=roundi(float(arena.sizes[actor])*2);var skin:int=int(row["avatar"])
			var arrow:Node2D=shot.get("arrow") as Node2D
			if bool(shot.get("drawn",false)) and Art.has_pose(row,"attack",skin) and sprite.texture==Art.sprite_pose(row,"attack",size,skin) and not is_instance_valid(arrow) and Grounded.planted_error(sprite)<=.05:drawn[raw_index]=actor
			if found_release or not drawn.has(raw_index) or drawn[raw_index]!=actor or not is_instance_valid(arrow) or not arrow.visible:continue
			var alpha:float=float(arrow.get_meta("team_archer_target_alpha",-1))
			var miss:bool=event["kind"]=="miss"
			var unique:int=0
			for node in arena._effects:
				if is_instance_valid(node) and not node.is_queued_for_deletion() and node.get_meta("team_archer_event",-1)==raw_index:unique+=1
			var authentic:bool=unique==1 and arrow.get_meta("team_archer_actor",-1)==actor and arrow.get_meta("team_archer_target",-1)==event["target"] and arrow.get_meta("team_archer_release_idle",false)==true and sprite.texture==Art.base_sprite(row,size,skin) and Grounded.planted_error(sprite)<=.05 and arena.bodies[actor].position==arena.positions[actor] and float(arrow.get_meta("team_archer_origin_alpha",0))>=.44 and arrow.get_meta("team_archer_miss",false)==miss and (alpha>=0.0 and alpha<.01 if miss else alpha>=.44)
			if not authentic:continue
			# Current actual camera control: center the actor and target,
			# capture an existing visible shaft. No frame or image edits.
			var focus:Vector2=(Vector2(arena.positions[actor])+Vector2(arena.positions[event["target"]]))*.5
			arena.set_zoom(1.35,focus)
			await RenderingServer.frame_post_draw
			if is_instance_valid(arrow) and arrow.visible and not arrow.is_queued_for_deletion() and _inspect_prefix(arena,actual):
				found_release=_snapshot(release_path)
				print("SOLO_VISUAL_ARCHER event=",raw_index," skill=",event["skill"]," actor_index=",actor," target_index=",event["target"]," origin_alpha=",arrow.get_meta("team_archer_origin_alpha")," target_alpha=",alpha," one_shaft=",unique==1," floor_error=",Grounded.planted_error(sprite))
			arena.set_zoom(1.0)
			# The live shot dictionary may change during the rendered frame.
			# Re-enumerate on the next loop rather than reuse an old iterator.
			break
		if found_full and found_release and found_cast and found_tether and arena.event_ndx>=54:break
	_check(found_full,"real native mass full frame with positive canonical prefix")
	_check(found_release,"actual owner Archer draw followed by exactly one verified released shaft")
	_check(found_cast and found_tether and max_shafts==1 and motion_floor<=.05 and motion_ground,"selected real mass caster, fixed readable plate/live tether, single shaft and planted floors")
	_check(mass_meter_attached and mass_meter.finish("mass"),"same-boundary real mass compact meter")
	_check(mass_meter.check_transaction_and_tree(result),"same recorded mass meter transaction/tree identity")
	print("BETA6_MASS_MOTION caster=",found_cast," tether=",found_tether," max_shafts=",max_shafts," floor_error=",motion_floor," painted_floor=",motion_ground)
	_check(Worker.digest(actual)==hash_before and Worker.digest(result["initial_units"])==formation_before and not game.save_enabled,"visual playback never rewrites canonical actual events/roster or enables live saves")
	var old_view:Variant=ui.get("active_battle")
	if is_instance_valid(old_view):old_view.skip()
	var sized_ok:bool=await SmallReplay.run(self,game,result["initial_units"],full_path.get_base_dir())
	_check(sized_ok,"real persistent actors, actual detailed Combat results and current native 1v1/2v2/5v5 renderer")
	var gear_ok:bool=await preload("res://tests/beta11_earned_outfit_capture.gd").run(self,ui,game,full_path.get_base_dir())
	_check(gear_ok,"actual earned outfit native profiles and authoritative precedence")
	print("SOLO_VISUAL_ACCEPTANCE passed=",errors.is_empty()," errors=",errors.size()," source=",source_sha," total_events=",actual.size())
	quit(0 if errors.is_empty() else 1)
