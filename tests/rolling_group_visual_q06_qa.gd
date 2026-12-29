extends "res://tests/beta9_party_ui_c02_qa.gd"
## Matched native visual fixture: actual own guild, real NPC deputy/tactician,
## settled raid loot and real party membership. --baseline unchanged parent.
const Guild=preload("res://scripts/guilds.gd")
const Role=preload("res://scripts/guild_tactics.gd")
const Experience=preload("res://scripts/tactics_experience.gd")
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
func willing(a:Dictionary)->bool:
	var p:Dictionary=a.get("profile",{});var identity:Dictionary=a.get("identity",{})
	return float(p.get("sociability",0.5))*.40+float(p.get("builds",0.5))*.20+float(identity.get("ambition",0.5))*.40>=.43
func world_digest()->String:return Worker.digest([game.time_min,game.rng.state,game.player,game.npcs,game.guilds,game.parties,game.activity_data])
func saved_receipt(id:String,kind:String)->bool:
	var disk:Dictionary=game._read_save_data(game._save_absolute())
	return disk.get("activity_data",{}).get("receipts",[]).filter(func(r):return r.get("id")==id and r.get("kind")==kind).size()==1
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated native save"):stop();return
	root.size=surface_size;game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_path="user://q06_social_visual.save"
	if not ck(game.player.is_empty() and game.create_character("QA Герой",0,"warrior","QA мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual isolated 1000 NPC world"):stop();return
	game.set_speed(0);fixture(game.player,30);game.player["gold"]=500
	if not await action(game.guild_create("Дозор рассвета",true)):stop();return
	var g:Dictionary=Guild.guild_of(game,game.player);var gid:String=str(g.id)
	var allies:Array=[]
	for npc in game.npcs:
		if Guild.guild_of(game,npc).is_empty() and Party.party_of(game,npc).is_empty() and willing(npc):allies.append(npc)
		if allies.size()==4:break
	if not ck(allies.size()==4,"four distinct actual NPC guildmates and prospective party allies"):stop();return
	for npc in allies:fixture(npc,30)
	for npc in allies:
		if not await action(Guild.apply(game,npc,gid)):stop();return
	var deputy:Dictionary=allies[0];var tactician:Dictionary=allies[1];var fighter:Dictionary=allies[2];var novice:Dictionary=allies[3]
	if not await action(game.guild_set_rank(str(deputy.id),"officer")) or not await action(game.guild_set_deputy(str(deputy.id),true)) or not await action(game.guild_set_rank(str(fighter.id),"veteran")):stop();return
	if not ck(Guild.tactics_offer(game,game.player,str(tactician.id)).ok and Role.consider_offer(game,g,tactician) and Role.commander_id(Role.active(game,g))==tactician.id and game.save_game(),"actual independently accepted NPC tactician, no fabricated XP"):stop();return
	g.next_raid_at=float(game.time_min)
	var raid:Dictionary=game.guild_raid(0,[str(deputy.id),str(tactician.id)],false);var raid_id:String=str(raid.get("job_id",""))
	if not ck(raid.get("ok",false) and await settle(raid_id) and saved_receipt(raid_id,"guild_raid") and g.last_raid.get("won",false) and g.bank.size()>=2,"actual real raid and durable two physical trophies"):stop();return
	if not await action(game.party_create("Стражи рассвета",true,3)) or not await action(game.party_set_goal(0,1,"normal",3,true)):stop();return
	var party:Dictionary=Party.party_of(game,game.player)
	for a in [deputy,fighter]:
		if not await action(game.party_invite(str(a.id))) or not await action(Party.respond_invite(game,a,str(party.id),true)):stop();return
	if not ck(party.members==["player",str(deputy.id),str(fighter.id)] and g.members.size()==5,"actual guild roster and actual accepted party roster"):stop();return
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene;ui.refresh_timer.stop()
	if not await pointer(ui.nav_buttons.get("guilds")):stop();return
	var before:String=world_digest()
	for a in Guild.members(game,gid):
		var id:String=str(a.id)
		if not ck(meta(ui.center,"guild_member_row",id)!=null and meta(ui.center,"guild_roster_rank",id).text==ui.guild_ui._role_name(Guild.member_role(g,a)),"exact visible own member and role "+id):stop();return
		if not baseline:
			var role_label:Label=meta(ui.center,"guild_roster_rank",id)
			if not ck(role_label.size.x>=maxf(24,role_label.get_minimum_size().x-1),"actual role badge has readable native width "+id):stop();return
	if not ck(meta(ui.center,"guild_roster_tactician",str(tactician.id)).text=="Тактик" and meta(ui.center,"guild_tactician_overview",str(tactician.id))!=null and meta(ui.center,"guild_own_leader_summary").text=="· ур. %d · ГС %s"%[game.player.level,ui._fmt(ui._gear_score(game.player))],"actual separate appointed roles and leader statistics"):stop();return
	if not baseline:
		if not ck(meta(ui.center,"guild_visual_masthead",true)!=null and meta(ui.center,"guild_visual_navigation",true)!=null and meta(ui.center,"guild_visual_leadership",true)!=null,"actual owned creative masthead, grouped navigation and compact leadership"):stop();return
	if not ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4 and world_digest()==before,"own guild width and read-only state"):stop();return
	ui.center_scroll.scroll_vertical=0;await frames(3)
	if not await capture("own-guild"):stop();return
	if not await pointer(button_with(ui.center,"Казна и трофеи")):stop();return
	if not ck(meta(ui.center,"guild_loot_candidate_button",str(g.bank[0].id))!=null and button_with(ui.center,"Выдачи и споры")!=null,"real bank custody and private decision route preserved"):stop();return
	var button:Control=meta(ui.center,"guild_loot_candidate_button",str(g.bank[0].id))
	ui.center_scroll.ensure_control_visible(button);await frames(3)
	if not await capture("treasury"):stop();return
	if not await pointer(button_with(ui.center,"Реестр")):stop();return
	var q:LineEdit=line_with(ui.center,"Поиск: гильдия или глава");q.text=str(g.name)
	if not await pointer(button_with(ui.center,"Найти")) or not await pointer(meta(ui.center,"guild_profile_id",gid)):stop();return
	if not ck(meta(ui.center,"guild_public_leader_summary").text=="· ур. %d · ГС %s"%[game.player.level,ui._fmt(ui._gear_score(game.player))] and meta(ui.center,"guild_public_deputy",str(deputy.id))!=null and meta(ui.center,"guild_tactician_overview",str(tactician.id))!=null and button_with(ui.center,"Выдачи и споры")==null,"actual public info preserves leader/deputy/tactician but private treasury not exposed"):stop();return
	if not baseline:
		if not ck(meta(ui.center,"guild_public_visual_masthead",true)!=null,"public atlas masthead"):stop();return
	if not ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"public width"):stop();return
	ui.center_scroll.scroll_vertical=0;await frames(3)
	if not await capture("public-guild"):stop();return
	if not await pointer(ui.nav_buttons.get("party")):stop();return
	for a in Party.members(game,str(party.id)):
		var id:String=str(a.id)
		if not ck(meta(ui.center,"social_party_member_row",id)!=null,"real own party participant "+id):stop();return
		if not baseline:
			var gs:Control=meta(ui.center,"party_visual_gs",id);var role:Control=meta(ui.center,"party_visual_role",id);var ready:Control=meta(ui.center,"party_visual_readiness",id)
			var reason:String=Party._available(game,a,str(party.difficulty),int(party.dungeon_id),int(party.stage))
			if not ck(gs!=null and gs.text==ui._fmt(ui._gear_score(a)) and role.text.begins_with(Party.role(a)) and ready.text==("Готов" if reason.is_empty() else reason),"actual source-derived GS/class role/readiness "+id):stop();return
			if not ck(role.size.x>=maxf(24,role.get_minimum_size().x-1),"actual party role badge native readable width "+id):stop();return
	if not baseline:
		if not ck(meta(ui.center,"party_visual_masthead",true)!=null and meta(ui.center,"party_visual_cards",true)!=null,"native owned party identity and lineup cards"):stop();return
	if not ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4 and world_digest()==before,"native party width and all read-only route data intact"):stop();return
	ui.center_scroll.scroll_vertical=0;await frames(3)
	if not await capture("own-party"):stop();return
	var row:Control=meta(ui.center,"social_party_member_row",str(deputy.id))
	if not await pointer(button_with(row,"Профиль")) or not ck(ui.current_tab=="profile" and ui.selected_profile==str(deputy.id),"actual native party profile route unchanged"):stop();return
	stop()
