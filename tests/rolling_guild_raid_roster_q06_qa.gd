extends "res://tests/beta9_party_ui_c02_qa.gd"
## Actual isolated guild, exact raid preflight, real team RSVP conflict and
## recorded raid receipt. --baseline runs the same starting fixture on the
## unchanged parent for a matching visual reproduction.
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
func quote(ids:Array)->Dictionary:
	return Guild.prepare_scheduled(game,game.player,"guild_raid",{"raid_id":0,"member_ids":ids},false)
func old_pick(a:Dictionary)->Button:
	return button_with(ui.center,"%s · %d эн."%[a.nick,ui._energy(a)])
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated native save"):stop();return
	root.size=surface_size;game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_path="user://q06_raid_draft.save"
	if not ck(game.player.is_empty() and game.create_character("QA Герой",0,"warrior","QA мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual isolated 1000 NPC world"):stop();return
	game.set_speed(0);fixture(game.player,30);game.player["gold"]=500
	if not await action(game.guild_create("Дозор рассвета",true)):stop();return
	var g:Dictionary=Guild.guild_of(game,game.player);var gid:String=str(g.id)
	var allies:Array=[]
	for npc in game.npcs:
		if Guild.guild_of(game,npc).is_empty() and Arena._team_of(game.team_arena_data,2,str(npc.id)).is_empty():allies.append(npc)
		if allies.size()==4:break
	if not ck(allies.size()==4,"four distinct real guild allies with free team slots"):stop();return
	for npc in allies:fixture(npc,30)
	for npc in allies:
		if not await action(Guild.apply(game,npc,gid)):stop();return
	var first:Dictionary=allies[0];var reserved:Dictionary=allies[1];var replacement:Dictionary=allies[2];var novice:Dictionary=allies[3]
	# Fixture only: the novice has insufficient level for the first raid.
	fixture(novice,1)
	if not await action(game.team_arena_create(2,"Северный дуэт")) or not await action(game.team_arena_recruit(2,str(reserved.id))):stop();return
	if not await action(game.team_arena_schedule(2,18,20)) or not await action(Arena.schedule(game,reserved,2,18,20)):stop();return
	var window:Dictionary={}
	for row in Arena.attendance_windows(game,str(reserved.id),360.0):
		if float(row.window_start_min)<float(game.time_min)+15.0 and float(row.end_time_min)>float(game.time_min):window=row;break
	if not ck(not window.is_empty() and not window.reserved,"real overlapping but unbooked team window"):stop();return
	g.next_raid_at=float(game.time_min)
	if not ck(quote([]).ok and not quote([str(first.id)]).ok and quote([str(first.id),str(reserved.id)]).ok,"exact canonical auto, incomplete manual and complete manual preflights"):stop();return
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene;ui.refresh_timer.stop()
	if not await pointer(ui.nav_buttons.get("guilds")) or not await pointer(button_with(ui.center,"Боссы и рейды")):stop();return
	if baseline:
		if not await pointer(old_pick(first)):stop();return
		var run:Button=button_with(ui.center,"Собрать отряд и начать рейд")
		if not ck(run!=null and not run.disabled and not quote([str(first.id)]).ok and ui.guild_ui.selected_members==[str(first.id)],"reproduced old true CTA despite canonical rejection of incomplete manual roster"):stop();return
		ui.center_scroll.ensure_control_visible(run);await frames(3)
		if not await capture("raid-before-incomplete"):stop();return
		stop();return
	var before:String=world_digest()
	var plan:Dictionary=quote([])
	if not ck(meta(ui.center,"raid_plan_reason",true).get_meta("raid_plan_ids")==plan.context.left_ids and not meta(ui.center,"raid_start",true).disabled and world_digest()==before,"actual automatic preview equals canonical lineup without side effects"):stop();return
	for a in [first,reserved,replacement,novice]:
		if not ck(meta(ui.center,"raid_member_gs",str(a.id)).text==ui._fmt(ui._gear_score(a)),"actual candidate GS "+str(a.id)):stop();return
	if not ck(meta(ui.center,"raid_member_status",str(novice.id)).text=="Нужен ур. 2" and meta(ui.center,"raid_member_pick",str(novice.id)).disabled,"truthful novice minimum and disabled choice"):stop();return
	if not await pointer(meta(ui.center,"raid_member_pick",str(first.id))):stop();return
	var run:Button=meta(ui.center,"raid_start",true)
	if not ck(run.disabled and ui.guild_ui.selected_members==[str(first.id)] and meta(ui.center,"raid_plan_reason",true).text.contains(str(quote([str(first.id)]).error)),"incomplete manual remains exact, disabled CTA and true canonical reason"):stop();return
	var badge:Control=meta(ui.center,"raid_cooldown_status",true)
	if not ck(badge!=null and badge.text=="Перезарядка завершена" and float(g.next_raid_at)<=float(game.time_min) and run.disabled,"boss cooldown ready never falsely claims incomplete roster is ready"):stop();return
	ui.center_scroll.ensure_control_visible(run);await frames(3)
	if not await capture("raid-after-incomplete") or not await pointer(run,false):stop();return
	if not ck(active_id().is_empty() and world_digest()==before,"blocked manual click changes no world, receipt or RNG"):stop();return
	if not await pointer(meta(ui.center,"raid_member_pick",str(reserved.id))):stop();return
	var ids:Array=[str(first.id),str(reserved.id)]
	plan=quote(ids)
	if not ck(plan.ok and not meta(ui.center,"raid_start",true).disabled and meta(ui.center,"raid_plan_reason",true).get_meta("raid_plan_ids")==["player"]+ids,"actual explicit valid trio exactly represented"):stop();return
	var ticket:Dictionary=Arena.set_attendance(game,reserved,str(window.window_key),true)
	if not await action(ticket):stop();return
	if not ck(game.save_game() and saved_receipt(str(ticket.job_id),"team_attendance") and str(reserved.id) in Guild._team_window_denied(game,g,float(game.time_min)),"real committed scheduled conflict with saved attendance receipt"):stop();return
	await refresh();before=world_digest()
	var blocked:Dictionary=quote(ids)
	if not ck(not blocked.ok and ui.guild_ui.selected_members==ids and meta(ui.center,"raid_member_pick",str(reserved.id)).button_pressed and meta(ui.center,"raid_member_status",str(reserved.id)).text=="Запись команды" and meta(ui.center,"raid_stale_picks",true).text.contains(str(reserved.nick)),"actual late team conflict retains exact manual choice and shows true culprit"):stop();return
	run=meta(ui.center,"raid_start",true)
	if not ck(run.disabled and meta(ui.center,"raid_plan_reason",true).text.contains(str(blocked.error)) and world_digest()==before,"actual canonical conflict blocks CTA, no reservation"):stop();return
	badge=meta(ui.center,"raid_cooldown_status",true)
	if not ck(badge!=null and badge.text=="Перезарядка завершена" and run.disabled,"boss cooldown badge remains distinct from actual attendance conflict"):stop();return
	ui.center_scroll.ensure_control_visible(run);await frames(3)
	ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"native raid roster width")
	if not await capture("raid-conflict-retained"):stop();return
	if not await pointer(meta(ui.center,"raid_remove_stale",true)):stop();return
	if not ck(ui.guild_ui.selected_members==[str(first.id)] and ui.guild_ui.raid_manual_draft and meta(ui.center,"raid_start",true).disabled,"explicit removal preserves manual mode and incomplete blocker"):stop();return
	if not await pointer(meta(ui.center,"raid_member_pick",str(first.id))):stop();return
	if not ck(ui.guild_ui.selected_members.is_empty() and ui.guild_ui.raid_manual_draft and meta(ui.center,"raid_start",true).disabled,"empty manual draft cannot silently turn into auto"):stop();return
	if not await pointer(meta(ui.center,"raid_auto",true)):stop();return
	plan=quote([])
	if not ck(plan.ok and not ui.guild_ui.raid_manual_draft and str(reserved.id) not in plan.context.left_ids and meta(ui.center,"raid_plan_reason",true).get_meta("raid_plan_ids")==plan.context.left_ids,"explicit reset enters actual auto excluding reserved NPC"):stop();return
	if not await pointer(meta(ui.center,"raid_member_pick",str(first.id))) or not await pointer(meta(ui.center,"raid_member_pick",str(replacement.id))):stop();return
	ids=[str(first.id),str(replacement.id)];plan=quote(ids)
	if not ck(plan.ok and meta(ui.center,"raid_plan_reason",true).get_meta("raid_plan_ids")==["player"]+ids,"real corrected exact manual roster"):stop();return
	if not await pointer(meta(ui.center,"raid_start",true)):stop();return
	var jid:String=active_id()
	if not ck(not jid.is_empty() and S.job(game,jid).context.left_ids==["player"]+ids,"real booked raid uses exact selected trio, not auto"):stop();return
	if not ck(await settle(jid) and saved_receipt(jid,"guild_raid") and g.last_raid.participants==["player"]+ids and not g.last_raid.scoreboard.is_empty(),"actual settled raid receipt and exact contribution report"):stop();return
	await refresh()
	if ui.current_tab=="battle":
		if not await pointer(button_with(ui.center,"‹ Вернуться")):stop();return
	if ui.current_tab!="guilds":
		if not await pointer(ui.nav_buttons.get("guilds")):stop();return
	if ui.guild_ui.section!="raid":
		if not await pointer(button_with(ui.center,"Боссы и рейды")):stop();return
	var remaining:int=maxi(0,ceili(float(g.next_raid_at)-float(game.time_min)))
	badge=meta(ui.center,"raid_cooldown_status",true)
	if not ck(remaining>0 and badge!=null and badge.text=="Перезарядка · %d мин."%remaining and meta(ui.center,"raid_start",true).disabled,"actual completed raid starts exact displayed cooldown; no fake readiness"):stop();return
	stop()
