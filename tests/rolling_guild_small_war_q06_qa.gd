extends "res://tests/beta9_party_ui_c02_qa.gd"
## Actual three guilds, NPC planner and team RSVP, plus canonical small war.
## --baseline uses same initial fixture on unchanged parent.
const Guild=preload("res://scripts/guilds.gd")
const Arena=preload("res://scripts/team_arena.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var baseline:bool=false
var surface_size:=Vector2i(1920,1080)
var output_dir:String=""
func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--baseline":baseline=true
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
func line_with(node:Node,placeholder:String)->LineEdit:
	if node is LineEdit and node.is_visible_in_tree() and node.placeholder_text==placeholder:return node
	for child in node.get_children():
		var f:=line_with(child,placeholder)
		if f!=null:return f
	return null
func saved_receipt(id:String,kind:String)->bool:
	var disk:Dictionary=game._read_save_data(game._save_absolute())
	return disk.get("activity_data",{}).get("receipts",[]).filter(func(r):return r.get("id")==id and r.get("kind")==kind).size()==1
func world_digest()->String:return Worker.digest([game.time_min,game.rng.state,game.player,game.npcs,game.guilds,game.team_arena_data,game.activity_data])
func quote(target:String,ids:Array)->Dictionary:
	return Guild.prepare_scheduled(game,game.player,"guild_war",{"target_guild_id":target,"member_ids":ids},false)
func old_pick(a:Dictionary)->Button:
	return button_with(ui.center,"%s · %d эн."%[a.nick,ui._energy(a)])
func old_attack(g:Dictionary)->Button:
	var label:Button=button_with(ui.center,str(g.name))
	return button_with(label.get_parent().get_parent(),"Объявить войну") if label!=null else null
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated native save"):stop();return
	root.size=surface_size;game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_path="user://q06_small_war.save"
	if not ck(game.player.is_empty() and game.create_character("QA Герой",0,"warrior","QA мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual isolated 1000 NPC world"):stop();return
	game.set_speed(0);fixture(game.player,30);game.player["gold"]=500
	if not await action(game.guild_create("Дозор рассвета",true)):stop();return
	var g:Dictionary=Guild.guild_of(game,game.player);var gid:String=str(g.id)
	var allies:Array=[]
	for npc in game.npcs:
		if Guild.guild_of(game,npc).is_empty() and Arena._team_of(game.team_arena_data,2,str(npc.id)).is_empty():allies.append(npc)
		if allies.size()==10:break
	if not ck(allies.size()==10,"ten distinct actual NPC guild participants"):stop();return
	for npc in allies:fixture(npc,30)
	for npc in allies.slice(0,4):
		if not await action(Guild.apply(game,npc,gid)):stop();return
	var first:Dictionary=allies[0];var reserved:Dictionary=allies[1];var replacement:Dictionary=allies[2];var extra:Dictionary=allies[3]
	var free_chief:Dictionary=allies[4];free_chief["gold"]=500
	if not await action(Guild.create(game,free_chief,"QA Соперник свободен",true)):stop();return
	var free:Dictionary=Guild.guild_of(game,free_chief);var free_id:String=str(free.id)
	if not await action(Guild.set_recruit_policy(game,free_chief,Guild.capacity(free),"mass",true,1)):stop();return
	for npc in allies.slice(5,7):
		if not await action(Guild.apply(game,npc,free_id)):stop();return
	var plan_chief:Dictionary=allies[7];plan_chief["gold"]=500
	if not await action(Guild.create(game,plan_chief,"QA Соперник с планом",true)):stop();return
	var planned:Dictionary=Guild.guild_of(game,plan_chief);var planned_id:String=str(planned.id)
	if not await action(Guild.set_recruit_policy(game,plan_chief,Guild.capacity(planned),"mass",true,1)):stop();return
	for npc in allies.slice(8,10):
		if not await action(Guild.apply(game,npc,planned_id)):stop();return
	if not await action(game.team_arena_create(2,"Северный дуэт")) or not await action(game.team_arena_recruit(2,str(reserved.id))):stop();return
	if not await action(game.team_arena_schedule(2,18,20)) or not await action(Arena.schedule(game,reserved,2,18,20)):stop();return
	var window:Dictionary={}
	for row in Arena.attendance_windows(game,str(reserved.id),360.0):
		if float(row.window_start_min)<float(game.time_min)+15.0 and float(row.end_time_min)>float(game.time_min):window=row;break
	if not ck(not window.is_empty() and not window.reserved,"actual overlapping unbooked team window"):stop();return
	# Fixture only removes first wait; the NPC's own normal planner chooses a
	# real event, exact time and eligible actual roster. No fabricated plan.
	for guild in [g,free,planned]:guild.next_war_at=float(game.time_min)
	planned.next_raid_at=float(game.time_min)+5.0
	if not ck(g.members.size()==5 and free.members.size()==3 and planned.members.size()==3,"all three canonical guild membership rosters populated"):stop();return
	var scheduled:bool=Guild._schedule_plan(game,planned,plan_chief)
	if not ck(Guild._rival_window_conflict(planned,float(game.time_min),float(game.time_min)),"actual NPC planner commits nearby rival event: "+str([scheduled,planned.get("activity_plan",{}),planned.get("next_plan_at",0),game.time_min,planned.members])):stop();return
	var rival_plan:Dictionary=planned.activity_plan.duplicate(true)
	var qfree:Dictionary=quote(free_id,[]);var qplanned:Dictionary=quote(planned_id,[])
	if not ck(qfree.ok and qfree.context.left_ids.size()==3 and qfree.context.right_ids.size()==3 and not qplanned.ok and qplanned.error.contains("другое ближайшее окно") and not quote(free_id,[str(first.id)]).ok,"exact preflights: 3×3 valid, nearby scheduled rival blocked and incomplete draft blocked"):stop();return
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene;ui.refresh_timer.stop()
	if not await pointer(ui.nav_buttons.get("guilds")) or not await pointer(button_with(ui.center,"Войны")):stop();return
	var search:LineEdit=line_with(ui.center,"Название братства");search.text="QA Соперник"
	if not await pointer(button_with(ui.center,"Найти")):stop();return
	if baseline:
		if not await pointer(old_pick(first)):stop();return
		var ready:Button=old_attack(free);var forbidden:Button=old_attack(planned)
		if not ck(ready!=null and not ready.disabled and forbidden!=null and not forbidden.disabled and not quote(free_id,[str(first.id)]).ok and not quote(planned_id,[str(first.id)]).ok,"reproduced old misleading enabled CTA for incomplete selection and actual rival plan"):stop();return
		ui.center_scroll.ensure_control_visible(forbidden);await frames(3)
		if not await capture("small-war-before"):stop();return
		stop();return
	var before:String=world_digest()
	var status:Control=meta(ui.center,"small_war_target_status",free_id);var blocked:Control=meta(ui.center,"small_war_target_status",planned_id)
	if not ck(status.get_meta("small_war_target_left")==qfree.context.left_ids and status.get_meta("small_war_target_right")==qfree.context.right_ids and not meta(ui.center,"small_war_start",free_id).disabled,"actual auto exact both teams with real rival cap"):stop();return
	if not ck(blocked.text==qplanned.error and meta(ui.center,"small_war_start",planned_id).disabled and world_digest()==before,"actual rival scheduled commitment shown and blocked; read-only"):stop();return
	if not await pointer(meta(ui.center,"small_war_pick",str(first.id))):stop();return
	var start:Button=meta(ui.center,"small_war_start",free_id);var forbidden:Button=meta(ui.center,"small_war_start",planned_id)
	if not ck(start.disabled and forbidden.disabled and ui.guild_ui.selected_war_members==[str(first.id)] and meta(ui.center,"small_war_target_status",free_id).text==quote(free_id,[str(first.id)]).error,"exact incomplete draft blocks both target CTAs"):stop();return
	ui.center_scroll.ensure_control_visible(forbidden);await frames(3)
	ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"native small war width")
	if not await capture("small-war-after") or not await pointer(start,false):stop();return
	if not ck(active_id().is_empty() and world_digest()==before,"disabled incomplete click changes no state or RNG"):stop();return
	if not await pointer(meta(ui.center,"small_war_pick",str(reserved.id))):stop();return
	var ids:Array=[str(first.id),str(reserved.id)]
	var plan:Dictionary=quote(free_id,ids)
	if not ck(plan.ok and not meta(ui.center,"small_war_start",free_id).disabled and meta(ui.center,"small_war_start",planned_id).disabled and meta(ui.center,"small_war_target_status",free_id).get_meta("small_war_target_left")==["player"]+ids,"actual exact valid manual trio can fight only valid rival"):stop();return
	if not await pointer(meta(ui.center,"small_war_pick",str(extra.id))):stop();return
	if not ck(not quote(free_id,ids+[str(extra.id)]).ok and meta(ui.center,"small_war_start",free_id).disabled,"enemy supports only 3; oversized chosen team truthfully blocked"):stop();return
	if not await pointer(meta(ui.center,"small_war_pick",str(extra.id))):stop();return
	forbidden=meta(ui.center,"small_war_start",planned_id)
	ui.center_scroll.ensure_control_visible(forbidden);await frames(3)
	if not await capture("small-war-rival-protected") or not await pointer(forbidden,false):stop();return
	if not ck(planned.activity_plan==rival_plan and active_id().is_empty(),"no war reserved against the rival's real event"):stop();return
	var attendance:Dictionary=Arena.set_attendance(game,reserved,str(window.window_key),true)
	if not await action(attendance):stop();return
	if not ck(game.save_game() and saved_receipt(str(attendance.job_id),"team_attendance") and str(reserved.id) in Guild._team_window_denied(game,g,float(game.time_min)),"actual persistent teammate reservation creates late conflict"):stop();return
	await refresh();before=world_digest()
	start=meta(ui.center,"small_war_start",free_id)
	if not ck(start.disabled and ui.guild_ui.selected_war_members==ids and meta(ui.center,"small_war_pick",str(reserved.id)).button_pressed and meta(ui.center,"small_war_pick",str(reserved.id)).get_meta("small_war_member_status")=="Запись команды" and meta(ui.center,"small_war_stale",true).text.contains(str(reserved.nick)) and not quote(free_id,ids).ok,"actual late conflict preserves manual selection, exact target denial"):stop();return
	ui.center_scroll.ensure_control_visible(start);await frames(3)
	if not await capture("small-war-manual-conflict"):stop();return
	if not await pointer(meta(ui.center,"small_war_remove_stale",true)):stop();return
	if not ck(ui.guild_ui.selected_war_members==[str(first.id)] and ui.guild_ui.war_manual_draft and meta(ui.center,"small_war_start",free_id).disabled,"explicit stale correction keeps insufficient manual draft"):stop();return
	if not await pointer(meta(ui.center,"small_war_pick",str(first.id))):stop();return
	if not ck(ui.guild_ui.selected_war_members.is_empty() and ui.guild_ui.war_manual_draft and meta(ui.center,"small_war_start",free_id).disabled,"empty manual list never implicitly becomes automatic"):stop();return
	if not await pointer(meta(ui.center,"small_war_auto",true)):stop();return
	plan=quote(free_id,[])
	if not ck(plan.ok and not ui.guild_ui.war_manual_draft and str(reserved.id) not in plan.context.left_ids and meta(ui.center,"small_war_target_status",free_id).get_meta("small_war_target_left")==plan.context.left_ids,"explicit reset enters exact canonical auto without booked member"):stop();return
	if not await pointer(meta(ui.center,"small_war_pick",str(first.id))) or not await pointer(meta(ui.center,"small_war_pick",str(replacement.id))):stop();return
	ids=[str(first.id),str(replacement.id)];plan=quote(free_id,ids)
	if not ck(plan.ok and meta(ui.center,"small_war_target_status",free_id).get_meta("small_war_target_left")==["player"]+ids,"manual corrected exact team"):stop();return
	if not await pointer(meta(ui.center,"small_war_start",free_id)):stop();return
	var jid:String=active_id();var job:Dictionary=S.job(game,jid)
	if not ck(not jid.is_empty() and job.context.left_ids==["player"]+ids and job.context.right_ids==plan.context.right_ids and job.context.enemy_guild_id==free_id,"actual booked war exact two lineups and rival"):stop();return
	if not ck(await settle(jid) and saved_receipt(jid,"guild_war") and g.last_war.participants==["player"]+ids and not g.last_war.scoreboard.is_empty(),"actual small war completed with exact real contribution report"):stop();return
	stop()
