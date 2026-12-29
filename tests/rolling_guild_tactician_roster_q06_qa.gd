extends "res://tests/beta9_party_ui_c02_qa.gd"
## Actual role records and native Main roster routes. Isolated fixture invokes
## the real NPC offer creator to exercise both record shapes without inventing
## experience, a battle, a receipt, a rank change, or player acceptance.
const Guild=preload("res://scripts/guilds.gd")
const Role=preload("res://scripts/guild_tactics.gd")
const Experience=preload("res://scripts/tactics_experience.gd")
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
func line_with(node:Node,placeholder:String)->LineEdit:
	if node is LineEdit and node.is_visible_in_tree() and node.placeholder_text==placeholder:return node
	for child in node.get_children():
		var f:=line_with(child,placeholder)
		if f!=null:return f
	return null
func saved_guild(gid:String)->Dictionary:
	var disk:Dictionary=game._read_save_data(game._save_absolute())
	for g in disk.get("guilds",[]):
		if g.get("id")==gid:return g
	return {}
func willing(a:Dictionary)->bool:
	var p:Dictionary=a.get("profile",{});var identity:Dictionary=a.get("identity",{})
	return float(p.get("sociability",0.5))*0.40+float(p.get("builds",0.5))*0.20+float(identity.get("ambition",0.5))*0.40>=0.43
func xp_matches(id:String)->bool:
	var xp:Dictionary=Experience.view(game.get_actor(id));var label:Control=meta(ui.center,"guild_roster_tactics_xp",id);var battles:Control=meta(ui.center,"guild_roster_tactics_battles",id)
	return label!=null and battles!=null and label.text=="Ур. %d · %s XP"%[int(xp.level),ui._fmt(xp.xp)] and battles.text=="Боёв с опытом: %d"%int(xp.qualified_battles)
func public_inspect(g:Dictionary)->bool:
	if not await pointer(button_with(ui.center,"Реестр")):return false
	var q:=line_with(ui.center,"Поиск: гильдия или глава")
	if not ck(is_instance_valid(q),"native guild registry search"):return false
	q.text=str(g.name)
	if not await pointer(button_with(ui.center,"Найти")) or not await pointer(meta(ui.center,"guild_profile_id",g.id)):return false
	return ck(ui.guild_ui.public_guild_id==g.id,"native exact public guild roster")
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated native save"):stop();return
	root.size=surface_size;game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_path="user://q06_guild_roles.save"
	if not ck(game.player.is_empty() and game.create_character("QA Герой",0,"warrior","QA мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual isolated 1000 NPC world"):stop();return
	game.set_speed(0);fixture(game.player,20)
	var actors:Array=[]
	for npc in game.npcs:
		if Guild.guild_of(game,npc).is_empty() and willing(npc):actors.append(npc)
		if actors.size()==3:break
	if not ck(actors.size()==3,"actual willing NPC chief, deputy and separate commander"):stop();return
	for npc in actors:fixture(npc,20)
	var chief:Dictionary=actors[0];var deputy:Dictionary=actors[1];var npc_tactic:Dictionary=actors[2];chief["gold"]=maxi(250,int(chief.gold))
	if not await action(Guild.create(game,chief,"Дозор рассвета",true)):stop();return
	var g:Dictionary=Guild.guild_of(game,chief);var gid:String=str(g.id)
	if not await action(Guild.set_recruit_policy(game,chief,Guild.capacity(g),"mass",true,1)):stop();return
	for npc in actors.slice(1,3):
		if not await action(Guild.apply(game,npc,gid)):stop();return
	if not await action(game.guild_apply(gid)):stop();return
	if not await action(Guild.set_rank(game,chief,str(deputy.id),"officer")) or not await action(Guild.set_deputy(game,chief,str(deputy.id),true)):stop();return
	var original_rank:String=str(game.player.guild_rank);var original_rights:Dictionary=Guild.member_rights(g,game.player);var original_xp:Dictionary=Experience.view(game.player)
	if not ck(Guild.member_role(g,deputy)=="deputy" and deputy.guild_rank=="officer" and g.leader_id==chief.id,"actual distinct deputy operating role and officer career rank"):stop();return
	if not ck(Role._offer_player(game,g,chief).ok and Role.active(game,g).is_empty() and Role.commander_id(Role.status(game,g).offer)=="player" and saved_guild(gid).tactics_appointment.offer.commander_id=="player","canonical durable NPC offer fixture, no forced player acceptance or XP"):stop();return
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene
	if not await pointer(ui.nav_buttons.get("guilds")):stop();return
	if not ck(meta(ui.center,"guild_roster_tactician","player")==null and meta(ui.center,"guild_tactician_unassigned",gid).text.contains("Ожидается"),"pending offer is not an active role"):stop();return
	if not await pointer(meta(ui.center,"guild_tactics_overview_open")):stop();return
	var prior:int=game._save_committed_generation
	if not await pointer(button_with(ui.center,"Принять назначение")):stop();return
	if not ck(Role.commander_id(Role.active(game,g))=="player" and not Role.active(game,g).has("npc_id") and game._save_committed_generation>prior and saved_guild(gid).tactics_appointment.active.commander_id=="player","actual player consent creates durable canonical human record shape"):stop();return
	if not ck(game.player.guild_rank==original_rank and Guild.member_rights(g,game.player)==original_rights and Experience.view(game.player)==original_xp,"acceptance changes neither career rights nor earned XP"):stop();return
	if not await pointer(button_with(ui.center,"Состав")):stop();return
	if not ck(meta(ui.center,"guild_roster_tactician","player").text=="Тактик" and meta(ui.center,"guild_roster_rank","player").text==Guild.rank_name(original_rank) and meta(ui.center,"guild_roster_rank",deputy.id).text=="Заместитель" and meta(ui.center,"guild_tactician_overview","player")!=null and xp_matches("player") and xp_matches(str(npc_tactic.id)),"human tactical badge and canonical XP coexist with independent rank/deputy"):stop();return
	ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"native own roster width")
	if not await capture("human-own-roster"):stop();return
	var filter:OptionButton=meta(ui.center,"guild_own_role_filter");filter.select(int(filter.get_meta("guild_own_role_filter")));filter.item_selected.emit(filter.selected);await frames(3)
	if not ck(meta(ui.center,"guild_member_row","player")!=null and meta(ui.center,"guild_member_row",chief.id)==null,"own tactician filter exact accepted identity"):stop();return
	filter=meta(ui.center,"guild_own_role_filter");filter.select(0);filter.item_selected.emit(0);await frames(3)
	if not await public_inspect(g):stop();return
	if not ck(meta(ui.center,"guild_public_deputy",deputy.id)!=null and meta(ui.center,"guild_tactician_overview","player")!=null and meta(ui.center,"guild_roster_tactician","player")!=null and meta(ui.center,"guild_public_leader_summary").text=="· ур. %d · ГС %s"%[chief.level,ui._fmt(ui._gear_score(chief))] and xp_matches("player"),"public profile displays all exact separate identities and leader level/GS"):stop();return
	ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"native public roster width")
	if not await capture("human-public-roster"):stop();return
	var q:=line_with(ui.center,"Ник, класс, звание, роль")
	if not ck(q!=null,"public role search native field"):stop();return
	q.text="тактик"
	if not await pointer(button_with(ui.center,"Найти")):stop();return
	if not ck(meta(ui.center,"guild_public_member_row","player")!=null and meta(ui.center,"guild_public_member_row",chief.id)==null,"public role search includes validated human record"):stop();return
	if not await pointer(button_with(ui.center,"Сброс")):stop();return
	var sort:OptionButton=meta(ui.center,"guild_public_tactics_sort");sort.select(int(sort.get_meta("guild_public_tactics_sort")));sort.item_selected.emit(sort.selected);await frames(3)
	if not ck(xp_matches("player") and xp_matches(str(deputy.id)) and xp_matches(str(chief.id)),"experience sort renders exact earned totals, not fabricated progression"):stop();return
	if not await pointer(meta(ui.center,"guild_public_deputy",deputy.id)) or not ck(ui.current_tab=="profile" and ui.selected_profile==deputy.id,"real deputy overview profile route"):stop();return
	if not await pointer(ui.nav_buttons.get("guilds")) or not await pointer(meta(ui.center,"guild_public_recruit_navigation",gid)):stop();return
	if not await pointer(meta(ui.center,"guild_tactics_overview_open")):stop();return
	prior=game._save_committed_generation
	if not await pointer(button_with(ui.center,"Сложить полномочия тактика")):stop();return
	if not ck(Role.active(game,g).is_empty() and game._save_committed_generation>prior and saved_guild(gid).tactics_appointment.get("active",{}).is_empty() and Guild.member_role(g,deputy)=="deputy" and Guild.member_rights(g,game.player)==original_rights,"actual durable voluntary resignation leaves rank, rights and deputy intact"):stop();return
	if not ck(Guild.tactics_offer(game,chief,str(npc_tactic.id)).ok and Role.consider_offer(game,g,npc_tactic) and Role.commander_id(Role.active(game,g))==npc_tactic.id and game.save_game() and saved_guild(gid).tactics_appointment.active.npc_id==npc_tactic.id,"actual NPC personality independently accepts canonical offer and persists NPC shape"):stop();return
	await refresh()
	if not await pointer(button_with(ui.center,"Состав")):stop();return
	if not ck(meta(ui.center,"guild_roster_tactician","player")==null and meta(ui.center,"guild_roster_tactician",npc_tactic.id)!=null and meta(ui.center,"guild_tactician_overview",npc_tactic.id)!=null and xp_matches(str(npc_tactic.id)),"human badge gone; true NPC commander appears without rights change"):stop();return
	if not await capture("npc-own-roster"):stop();return
	stop()
