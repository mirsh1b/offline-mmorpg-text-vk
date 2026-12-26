extends SceneTree
# Isolated source-only capture harness; uses the unmodified game's canonical QA
# fixture, main scene, actual replay and actual meter. Does not fabricate events,
# change UI controls, alter stats, or open any user's save.
var source_sha:String=""
var full_path := ""
var close_path := ""
func _initialize()->void:
	_run.call_deferred()
func fail(reason:String)->void:
	printerr("NATIVE_MASS_CAPTURE_FAIL ",reason)
	quit(1)
func frames(n:int=3)->void:
	for _i in range(n):await process_frame
func capture(path:String,expected:Vector2i=Vector2i(1920,1080))->bool:
	await frames(2)
	await RenderingServer.frame_post_draw
	var arena:Control=current_scene.active_battle.team_view
	var m:Dictionary=arena.mass_text_metrics();var overflow:int=0
	for id in arena.rows:
		if not arena.mass_stats_layout(id).get("fits",false):overflow+=1
	print("NATIVE_SCREEN_TEXT physical_window=",root.size," physical_metrics=",m," stat_overflow=",overflow," screen_transform=",arena.stage.get_screen_transform().get_scale()," stretch=",root.get_stretch_transform().get_scale()," logical_stage=",arena.stage.scale)
	var image:Image=root.get_texture().get_image()
	if image==null or image.is_empty() or image.get_size()!=expected:
		printerr("invalid native frame ",root.size," got ",image.get_size() if image!=null else Vector2i.ZERO)
		return false
	if image.save_png(path)!=OK:return false
	print("NATIVE_RAW_FRAME ",path," size=",image.get_size()," renderer=",RenderingServer.get_video_adapter_name()," git=",source_sha)
	return true
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--full="):full_path=arg.trim_prefix("--full=")
		if arg.begins_with("--close="):close_path=arg.trim_prefix("--close=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	if DisplayServer.get_name()=="headless" or full_path.is_empty():fail("live graphics display + output path required");return
	root.borderless=true
	root.size=Vector2i(1920,1080)
	root.position=Vector2i.ZERO
	var game:Node=root.get_node("Game")
	game.save_enabled=false
	game.activity_worker_count=1
	game.save_path="user://native_mass_capture_c02.save"
	if change_scene_to_file("res://scenes/main.tscn")!=OK:fail("main scene launch");return
	await frames(5)
	var ui:Control=current_scene
	if not is_instance_valid(ui):fail("main scene missing");return
	var qa:Variant=load("res://scripts/game_visual_qa.gd").new(game)
	print("NATIVE_MASS_CAPTURE start canonical QA fixture renderer=",RenderingServer.get_video_adapter_name()," root_size=",root.size)
	await qa.run("mass")
	var result:Dictionary=ui.get("battle_result")
	if not result.get("ok",false) or not result.get("mass_mode",false) or result.get("initial_units",[]).size()!=60:fail("canonical QA fixture did not produce actual mass result "+str(result.get("error","")));return
	var sides:Dictionary={0:0,1:0}
	for row in result["initial_units"]:sides[row["side"]]+=1
	if sides[0]!=30 or sides[1]!=30:fail("incorrect roster "+str(sides));return
	var total:int=result.get("events",[]).size()
	var target:int=mini(24,maxi(3,total/5))
	var deadline:int=Time.get_ticks_msec()+120000
	var max_dps:float=0.0
	var meter_state:Dictionary={}
	var arena:Variant=null
	while Time.get_ticks_msec()<deadline:
		await process_frame
		var view:Variant=ui.get("active_battle")
		var meter:Variant=ui.get("active_battle_meter")
		if not is_instance_valid(view) or not is_instance_valid(meter) or not meter.visible:continue
		arena=view.team_view
		if not is_instance_valid(arena) or not arena.mass_mode or arena.rows.size()!=60:continue
		meter_state=meter.meter_snapshot()
		if meter_state.get("authoritative",false):fail("replay ended before capturing a real prefix");return
		if int(meter_state.get("visible_events",0))<target:continue
		max_dps=0
		for row in meter_state.get("rows",[]):max_dps=maxf(max_dps,float(row.get("dps",0.0)))
		if max_dps>0 and int(meter_state.get("canonical_elapsed_ms",0))>0:break
	if max_dps<=0.0 or not is_instance_valid(arena):fail("no positive DPS in actual displayed replay prefix");return
	# The real UI already has the meter enabled; wait one of its real refresh
	# intervals so the visible labels reflect the meter snapshot, not only data.
	await create_timer(.14).timeout
	meter_state=ui.active_battle_meter.meter_snapshot()
	if meter_state.get("authoritative",false) or int(meter_state["visible_events"])>=total:fail("terminal result unexpectedly before capture");return
	print("NATIVE_MASS_EVIDENCE sides=",sides," distinct=",arena.rows.size()," source_event_count=",total," shown_prefix=",meter_state["visible_events"]," canonical_ms=",meter_state["canonical_elapsed_ms"]," max_dps=",max_dps," zoom=",arena.camera_state()," save_enabled=",game.save_enabled)
	var real_meta:Dictionary=arena._actor_presentation
	var vip_count:int=0;var guild_count:int=0;var league_count:int=0
	for meta in real_meta.values():
		if meta.has("vip"):vip_count+=1
		if meta.has("guild_id"):guild_count+=1
		if meta.has("league"):league_count+=1
	print("NATIVE_POLISH_META ids=",real_meta.size()," vip=",vip_count," guild=",guild_count," league=",league_count," compact_rect=",arena.mass_nameplate_rect(0).size, " detailed=",arena.mass_nameplates_detailed)
	if not await capture(full_path):fail("PNG save failed");return
	if not close_path.is_empty() and not ui.active_battle_meter.meter_snapshot().get("authoritative",false):
		root.size=Vector2i(2560,1440)
		await frames(5)
		if not await capture(close_path,Vector2i(2560,1440)):printerr("Optional 2560 capture unavailable")
	quit(0)
