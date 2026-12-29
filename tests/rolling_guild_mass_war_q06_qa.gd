extends "res://tests/beta9_party_ui_c02_qa.gd"
## Isolated legal 30x30 fixture of 91 distinct actual world actors; levels
## and roster setup only. NPC planner, attendance, booking and result are
## real canonical actions. --baseline uses same fixture on unchanged parent.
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
	return Guild.prepare_scheduled(game,game.player,"guild_mass_war",{"target_guild_id":target,"member_ids":ids},false)
func label_with(node:Node,title:String)->Label:
	if node is Label and node.is_visible_in_tree() and node.text==title:return node
	for child in node.get_children():
		var f:=label_with(child,title)
		if f!=null:return f
	return null
func old_attack(g:Dictionary)->Button:
	var label:Label=label_with(ui.center,str(g.name))
	return button_with(label.get_parent().get_parent(),"Война 30×30") if label!=null else null
func dialog_with(node:Node,key:String,wanted:Variant)->AcceptDialog:
	if node is AcceptDialog and node.visible and node.get_meta(key,null)==wanted:return node
	for child in node.get_children():
		var f:=dialog_with(child,key,wanted)
		if f!=null:return f
	return null
func dialog_press(dialog:AcceptDialog)->bool:
	if not ck(is_instance_valid(dialog) and dialog.visible,"actual visible modal"):return false
	var b:Button=dialog.get_ok_button();var p:Vector2=b.get_global_rect().get_center()+Vector2(dialog.position)
	if not ck(root.get_visible_rect().has_point(p),"modal close pointer in viewport"):return false
	var events:=[0];dialog.confirmed.connect(func():events[0]+=1,CONNECT_ONE_SHOT)
	var motion:=InputEventMouseMotion.new();motion.position=p;motion.global_position=p;root.push_input(motion,true);await frames(1)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=p;ev.global_position=p;root.push_input(ev,true);await frames(1)
	await frames(2)
	if events[0]==1:clicks+=1
	return ck(events[0]==1,"actual modal close pointer")
func populate(g:Dictionary,target:int)->bool:
	# Fixture only: use actual canonical membership helper with the same
	# capacity/level checks as the existing 30x30 QA, never invent a fighter.
	g.level=9;g.recruit_target=32;g.open=true;g.min_level=1;g.strategy="balanced"
	for a in game.npcs:
		if g.members.size()>=target:break
		if not Guild.guild_of(game,a).is_empty():continue
		if not Guild._join(game,a,g).get("ok",false):return false
	if g.members.size()!=target:return false
	for a in Guild.members(game,str(g.id)):
		fixture(a,30);a["base_schedule"]=a.schedule.duplicate(true);a["fatigue"]=0.0
		game.activity_data["physiology"].erase(a.id);S.transition_presence(game,str(a.id),true)
	return true
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated native save"):stop();return
	root.size=surface_size;game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_path="user://q06_mass_war.save"
	if not ck(game.player.is_empty() and game.create_character("QA Герой",0,"warrior","QA мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual isolated 1000 NPC world"):stop();return
	game.set_speed(0);fixture(game.player,30);game.player["gold"]=500
	if not await action(game.guild_create("Дозор рассвета",true)):stop();return
	var g:Dictionary=Guild.guild_of(game,game.player);var gid:String=str(g.id)
	var free:Dictionary=game.guilds[0];var free_id:String=str(free.id)
	var planned:Dictionary=game.guilds[1];var planned_id:String=str(planned.id)
	if not ck(populate(g,31) and populate(free,30) and populate(planned,30),"three actual distinct membership rosters, legal fixture levels and energy"):stop();return
	var seen:Dictionary={}
	for guild in [g,free,planned]:
		for id in guild.members:
			if not ck(not seen.has(id) and not game.get_actor(id).is_empty() and Guild.guild_of(game,game.get_actor(id)).id==guild.id,"real unique roster identity "+str(id)):stop();return
			seen[id]=true
	if not ck(seen.size()==91 and g.members.size()==31 and free.members.size()==30 and planned.members.size()==30,"91 persistent actual actors, zero fillers"):stop();return
	var reserved:Dictionary={}
	for id in g.members:
		if id!="player" and Arena._team_of(game.team_arena_data,2,id).is_empty():reserved=game.get_actor(id);break
	if not ck(not reserved.is_empty(),"real own member with free arena slot"):stop();return
	if not await action(game.team_arena_create(2,"Северный дуэт")) or not await action(game.team_arena_recruit(2,str(reserved.id))):stop();return
	if not await action(game.team_arena_schedule(2,18,20)) or not await action(Arena.schedule(game,reserved,2,18,20)):stop();return
	var window:Dictionary={}
	for row in Arena.attendance_windows(game,str(reserved.id),360.0):
		if float(row.window_start_min)<float(game.time_min)+15.0 and float(row.end_time_min)>float(game.time_min):window=row;break
	if not ck(not window.is_empty() and not window.reserved,"actual overlapping unbooked team window"):stop();return
	# Fixture removes only first wait. The rival's own planner creates its
	# actual near event, including its real roster/manager.
	for guild in [g,free,planned]:guild.next_mass_war_at=float(game.time_min);guild.next_war_at=float(game.time_min)
	planned.next_raid_at=float(game.time_min)+5.0
	var chief:Dictionary=game.get_actor(str(planned.leader_id))
	var scheduled:bool=Guild._schedule_plan(game,planned,chief)
	if not ck(Guild._rival_window_conflict(planned,float(game.time_min),float(game.time_min)),"actual NPC planner commits nearby rival event: "+str([scheduled,planned.get("activity_plan",{})])):stop();return
	var rival_plan:Dictionary=planned.activity_plan.duplicate(true)
	var qfree:Dictionary=quote(free_id,[]);var qplanned:Dictionary=quote(planned_id,[])
	if not ck(qfree.ok and qfree.context.left_ids.size()==30 and qfree.context.right_ids.size()==30 and not qplanned.ok and qplanned.error.contains("другое ближайшее окно"),"exact canonical 30×30 vs blocked scheduled rival"):stop();return
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene;ui.refresh_timer.stop()
	if not await pointer(ui.nav_buttons.get("guilds")) or not await pointer(button_with(ui.center,"Войны")) or not await pointer(button_with(ui.center,"30 × 30 · Массовая война")):stop();return
	if baseline:
		var old_free:Button=old_attack(free);var old_planned:Button=old_attack(planned)
		if not ck(old_free!=null and not old_free.disabled and old_planned!=null and not old_planned.disabled and not qplanned.ok,"old falsely allows war against genuine protected NPC event"):stop();return
		ui.center_scroll.ensure_control_visible(old_planned);await frames(3)
		if not await capture("mass-war-before"):stop();return
		stop();return
	var before:String=world_digest()
	var status:Control=meta(ui.center,"mass_war_target_status",free_id);var blocked:Control=meta(ui.center,"mass_war_target_status",planned_id)
	if not ck(status.get_meta("mass_war_target_left")==qfree.context.left_ids and status.get_meta("mass_war_target_right")==qfree.context.right_ids and not meta(ui.center,"mass_war_start",free_id).disabled,"actual automatic 30×30 both lineups equal canonical"):stop();return
	if not ck(blocked.text==qplanned.error and meta(ui.center,"mass_war_start",planned_id).disabled and meta(ui.center,"mass_war_preview",planned_id).disabled and world_digest()==before,"actual rival plan reason and blocked start/preview untouched world"):stop();return
	var forbidden:Button=meta(ui.center,"mass_war_start",planned_id)
	ui.center_scroll.ensure_control_visible(meta(ui.center,"mass_war_preview",planned_id));await frames(3)
	ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"native mass war width")
	if not await capture("mass-war-after") or not await pointer(forbidden,false):stop();return
	if not await pointer(meta(ui.center,"mass_war_preview",free_id)):stop();return
	var dialog:AcceptDialog=dialog_with(ui,"mass_roster_dialog",free_id)
	if not ck(dialog!=null and dialog.visible,"actual 60-person roster dialog"):stop();return
	for side in [0,1]:
		for id in qfree.context.left_ids if side==0 else qfree.context.right_ids:
			var l:Control=meta(dialog,"mass_roster_actor",id)
			if not ck(l!=null and l.get_meta("mass_roster_side")==side and l.text.contains(str(game.get_actor(id).nick)),"exact preview identity "+str(id)):stop();return
	if not ck(world_digest()==before,"60-person read-only preview no state/RNG changes"):stop();return
	if not await capture("mass-war-preview") or not await dialog_press(dialog):stop();return
	if not await pointer(meta(ui.center,"mass_war_pick",str(reserved.id))):stop();return
	if not ck(meta(ui.center,"mass_war_start",free_id).disabled and ui.guild_ui.mass_manual_draft and ui.guild_ui.mass_members==[str(reserved.id)],"incomplete manual 2/30 cannot reserve"):stop();return
	var attendance:Dictionary=Arena.set_attendance(game,reserved,str(window.window_key),true)
	if not await action(attendance):stop();return
	if not ck(game.save_game() and saved_receipt(str(attendance.job_id),"team_attendance") and str(reserved.id) in Guild._team_window_denied(game,g,float(game.time_min)),"actual teammate RSVP durably creates late conflict"):stop();return
	await refresh();before=world_digest()
	var pick:Control=meta(ui.center,"mass_war_pick",str(reserved.id))
	if not ck(pick!=null and pick.button_pressed and pick.get_meta("mass_war_member_status")=="Запись команды" and meta(ui.center,"mass_war_stale",true).text.contains(str(reserved.nick)) and ui.guild_ui.mass_members==[str(reserved.id)] and meta(ui.center,"mass_war_start",free_id).disabled,"real conflicting pick retained, not silently switched to auto"):stop();return
	var live:Array=meta(ui.center,"mass_own_available").get_meta("mass_own_available",[])
	if not ck(live.size()==30 and not str(reserved.id) in live,"confirmed reserved NPC excluded from real available count"):stop();return
	ui.center_scroll.ensure_control_visible(meta(ui.center,"mass_war_remove_stale",true));await frames(3)
	if not await capture("mass-war-retained-conflict") or not await pointer(meta(ui.center,"mass_war_remove_stale",true)):stop();return
	if not ck(ui.guild_ui.mass_members.is_empty() and ui.guild_ui.mass_manual_draft and meta(ui.center,"mass_war_start",free_id).disabled and world_digest()==before,"empty manual list after explicit removal stays blocked and world unchanged"):stop();return
	if not await pointer(meta(ui.center,"mass_war_auto",true)):stop();return
	var plan:Dictionary=quote(free_id,[])
	if not ck(plan.ok and not ui.guild_ui.mass_manual_draft and str(reserved.id) not in plan.context.left_ids and meta(ui.center,"mass_war_target_status",free_id).get_meta("mass_war_target_left")==plan.context.left_ids,"explicit reset enters exact canonical auto excluding booked member"):stop();return
	var picked:Array=[]
	for id in g.members:
		if id in ["player",str(reserved.id)]:continue
		if not await pointer(meta(ui.center,"mass_war_pick",id)):stop();return
		picked.append(id)
	if not ck(picked.size()==29 and ui.guild_ui.mass_members==picked and ui.guild_ui.mass_manual_draft,"29 manual real allied picks via actual pointers"):stop();return
	plan=quote(free_id,picked)
	if not ck(plan.ok and meta(ui.center,"mass_war_target_status",free_id).get_meta("mass_war_target_left")==["player"]+picked and meta(ui.center,"mass_war_target_status",free_id).get_meta("mass_war_target_right")==plan.context.right_ids and not meta(ui.center,"mass_war_start",free_id).disabled and meta(ui.center,"mass_war_start",planned_id).disabled and planned.activity_plan==rival_plan,"corrected exact real 30×30 while rival's actual plan intact"):stop();return
	if not await pointer(meta(ui.center,"mass_war_start",free_id)):stop();return
	var jid:String=active_id();var job:Dictionary=S.job(game,jid)
	if not ck(not jid.is_empty() and job.context.left_ids==["player"]+picked and job.context.right_ids==plan.context.right_ids and job.context.enemy_guild_id==free_id and job.real_ids.size()==60 and job.costs.size()==60 and job.costs.values().all(func(e):return e==25),"actual booked exact distinct 60 real actors, energy charged by engine"):stop();return
	if not ck(await settle(jid) and saved_receipt(jid,"guild_mass_war") and g.last_mass_war.participants==["player"]+picked and g.last_mass_war.opponents==plan.context.right_ids and g.last_mass_war.scoreboard.size()==60,"actual completed 30×30 exact rosters; durable receipt and all 60 scoreboard rows"):stop();return
	stop()
