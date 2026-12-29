extends "res://tests/beta9_party_ui_c02_qa.gd"
## Real guild planning, approved team schedule and voluntary RSVP receipts.
## Actor levels/funds and free hours are controlled fixture data only.
const Guild=preload("res://scripts/guilds.gd")
const Arena=preload("res://scripts/team_arena.gd")
const Calendar=preload("res://scripts/ui_calendar.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var surface_size:=Vector2i(1920,1080)
var output_dir:String=""
func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":surface_size=Vector2i(1600,900)
		if arg.begins_with("--out="):output_dir=arg.trim_prefix("--out=")
	super._initialize()
func capture(name:String)->bool:
	if output_dir.is_empty():return true
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	return ck(image!=null and image.get_size()==surface_size and DisplayServer.window_get_size()==surface_size and image.save_png(output_dir.path_join(name+".png"))==OK,"native PNG "+name)
func button_with(node:Node,title:String)->Button:
	if node is Button and node.is_visible_in_tree() and node.text==title:return node
	for child in node.get_children():
		var f:=button_with(child,title)
		if f!=null:return f
	return null
func row_for(rows:Array,id:String)->Dictionary:
	for row in rows:
		if row.get("id")==id:return row
	return {}
func saved_receipt(id:String,kind:String)->bool:
	var disk:Dictionary=game._read_save_data(game._save_absolute())
	return disk.get("activity_data",{}).get("receipts",[]).filter(func(r):return r.get("id")==id and r.get("kind")==kind).size()==1
func world_digest()->String:
	return Worker.digest([game.time_min,game.rng.state,game.player,game.npcs,game.team_arena_data,game.guilds,game.activity_data])
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated native save"):stop();return
	root.size=surface_size;game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_path="user://q06_calendar_conflict.save"
	if not ck(game.player.is_empty() and game.create_character("QA Герой",0,"warrior","QA мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual isolated 1000 NPC world"):stop();return
	game.set_speed(0);fixture(game.player,20)
	var actors:Array=[]
	for npc in game.npcs:
		if Guild.guild_of(game,npc).is_empty():actors.append(npc)
		if actors.size()==4:break
	if not ck(actors.size()==4,"four real NPC actors"):stop();return
	for npc in actors:fixture(npc,20)
	var chief:Dictionary=actors[0];chief["gold"]=maxi(250,int(chief.gold))
	if not await action(Guild.create(game,chief,"Дозор рассвета",true)):stop();return
	var g:Dictionary=Guild.guild_of(game,chief);var gid:String=str(g.id)
	if not await action(Guild.set_recruit_policy(game,chief,Guild.capacity(g),"mass",true,1)):stop();return
	for npc in actors.slice(1,3):
		if not await action(Guild.apply(game,npc,gid)):stop();return
	if not await action(game.guild_apply(gid)):stop();return
	g["next_war_at"]=float(game.time_min)+180.0;g["next_raid_at"]=float(game.time_min)+5.0
	if not ck(Guild._schedule_plan(game,g,chief),"actual NPC guild planner creates optional raid window"):stop();return
	var plan:Dictionary=g.activity_plan;var pid:String=str(plan.id)
	var plan_at:float=game.calendar_minutes()+float(plan.at)-float(game.time_min)
	if not await action(game.team_arena_create(2,"Северный дуэт")) or not await action(game.team_arena_recruit(2,str(actors[3].id))):stop();return
	if not await action(game.team_arena_schedule(2,18,20)) or not await action(Arena.schedule(game,actors[3],2,18,20)):stop();return
	var window:Dictionary={}
	for row in Arena.attendance_windows(game,"player",360.0):
		if float(row.calendar_min)<=plan_at and float(row.end_calendar_min)>plan_at:window=row;break
	if not ck(not window.is_empty(),"actual approved arena window overlaps current guild plan"):stop();return
	var key:String=str(window.window_key)
	if not await action(game.team_arena_set_attendance(key,true)):stop();return
	var bare:Dictionary=row_for(Guild.upcoming_activities(game,game.player,360),pid)
	var quote:Dictionary=Guild._quote_action(game,game.player,"guild_attendance",{"plan_id":pid,"attend":true})
	if not ck(bare.can_reserve and not quote.ok and not quote.error.is_empty(),"reproduced discrepancy: projected guild eligibility but real canonical conflict"):stop();return
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene
	if not await pointer(button_with(ui.center,"Календарь")):stop();return
	if not ck(ui.current_tab=="calendar","actual global calendar entry"):stop();return
	var before:String=world_digest();var rows:Array=ui.calendar_ui._collect();var blocked:Dictionary=row_for(rows,pid)
	if not ck(world_digest()==before,"calendar read-only: no world, RNG or receipt mutation"):stop();return
	if not ck(not blocked.can_reserve and blocked.reason==quote.error and blocked.conflict and blocked.conflicts_with.size()==1 and blocked.conflicts_with[0].id==key,"exact canonical blocked reason and named actual conflicting team"):stop();return
	var action_button:Control=meta(ui.center,"calendar_attendance_action",pid)
	if not ck(action_button.disabled and action_button.tooltip_text==quote.error and meta(ui.center,"calendar_conflict_detail",pid).text.contains("Северный дуэт"),"native calendar displays exact blocked reason and team name"):stop();return
	if not await pointer(action_button,false) or not ck(active_id().is_empty(),"disabled overlapping guild RSVP does not start activity"):stop();return
	ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"native calendar width")
	if not await capture("team-conflicts-guild"):stop();return
	if not await pointer(ui.nav_buttons.get("guilds")) or not await pointer(button_with(ui.center,"Календарь")):stop();return
	var local:Control=meta(ui.center,"guild_calendar_attendance_action",pid)
	if not ck(local.disabled and local.tooltip_text==quote.error and meta(ui.center,"guild_calendar_attendance_reason",pid).text==quote.error,"guild-local calendar same canonical preflight"):stop();return
	if not await capture("local-guild-blocked"):stop();return
	if not await pointer(button_with(ui.center,"Открыть общий календарь")) or not await pointer(button_with(ui.center,"Мои записи")):stop();return
	if not ck(meta(ui.center,"calendar_event",key)!=null and meta(ui.center,"calendar_event",pid)==null and meta(ui.center,"calendar_next_my_event",key)!=null,"my records filter only real selected team RSVP; exact next personal booking"):stop();return
	if not await capture("my-team-booking"):stop();return
	if not await pointer(meta(ui.center,"calendar_attendance_action",key)):stop();return
	var id:String=active_id()
	if not ck(await settle(id) and saved_receipt(id,"team_attendance") and not row_for(Arena.attendance_windows(game,"player",360.0),key).reserved,"actual removal of team RSVP, durable receipt"):stop();return
	await refresh()
	if not ck(meta(ui.center,"calendar_event",key)==null and meta(ui.center,"calendar_next_my_event","")!=null,"my records excludes cancelled window immediately"):stop();return
	if not await pointer(button_with(ui.center,"Гильдия")):stop();return
	var can:Control=meta(ui.center,"calendar_attendance_action",pid)
	if not ck(not can.disabled and can.text=="Участвовать","guild RSVP unlocks after real cancellation"):stop();return
	if not await pointer(can):stop();return
	id=active_id()
	if not ck(await settle(id) and saved_receipt(id,"guild_attendance") and "player" in g.activity_plan.reserved_ids,"actual saved guild RSVP, no battle result invented"):stop();return
	await refresh()
	if not await pointer(button_with(ui.center,"Арена")):stop();return
	var ar:Dictionary=row_for(ui.calendar_ui._collect(),key)
	var expected_status:Dictionary=Arena.attendance_status(game,game.player,key,true)
	if not ck(not ar.can_reserve and ar.reason==expected_status.reason and ar.conflict and ar.conflicts_with.size()==1 and ar.conflicts_with[0].id==pid and meta(ui.center,"calendar_attendance_action",key).disabled,"reverse overlap uses real guild booking, exact arena admission reason"):stop();return
	if not await capture("guild-conflicts-team"):stop();return
	if not await pointer(button_with(ui.center,"Мои записи")):stop();return
	if not ck(meta(ui.center,"calendar_event",pid)!=null and meta(ui.center,"calendar_event",key)==null and meta(ui.center,"calendar_next_my_event",pid)!=null,"my records switches from cancelled team to exact guild RSVP"):stop();return
	if not await pointer(meta(ui.center,"calendar_attendance_action",pid)):stop();return
	id=active_id()
	ck(await settle(id) and saved_receipt(id,"guild_attendance") and not "player" in g.activity_plan.reserved_ids,"actual guild cancellation releases recorded attendance")
	stop()
