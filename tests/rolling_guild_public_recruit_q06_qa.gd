extends "res://tests/beta9_party_ui_c02_qa.gd"
## Public guild recruitment uses canonical reservations and durable receipts.
## Actor levels/funds and current hours are isolated deterministic fixtures.
const Guild=preload("res://scripts/guilds.gd")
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
func line_with(node:Node,placeholder:String)->LineEdit:
	if node is LineEdit and node.is_visible_in_tree() and node.placeholder_text==placeholder:return node
	for child in node.get_children():
		var f:=line_with(child,placeholder)
		if f!=null:return f
	return null
func button_with(node:Node,title:String)->Button:
	if node is Button and node.is_visible_in_tree() and node.text==title:return node
	for child in node.get_children():
		var f:=button_with(child,title)
		if f!=null:return f
	return null
func inspect(g:Dictionary)->bool:
	if not ui.guild_ui.public_guild_id.is_empty():
		if not await pointer(button_with(ui.center,"‹ Реестр")):return false
	var q:=line_with(ui.center,"Поиск: гильдия или глава")
	if not ck(is_instance_valid(q),"actual guild directory search field"):return false
	q.text=str(g.name)
	if not await pointer(button_with(ui.center,"Найти")):return false
	if not await pointer(meta(ui.center,"guild_profile_id",g.id)):return false
	return ck(ui.guild_ui.public_guild_id==g.id and meta(ui.center,"guild_public_leader_summary").text.contains("ур."),"actual public profile identity/leader summary")
func saved_receipt(id:String,kind:String)->bool:
	var disk:Dictionary=game._read_save_data(game._save_absolute())
	return disk.get("activity_data",{}).get("receipts",[]).filter(func(r):return r.get("id")==id and r.get("kind")==kind).size()==1
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated native save"):stop();return
	root.size=surface_size;game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_path="user://q06_public_guild.save"
	if not ck(game.player.is_empty() and game.create_character("QA Герой",0,"warrior","QA мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual isolated 1000 NPC world"):stop();return
	game.set_speed(0);fixture(game.player,12)
	var chiefs:Array=[]
	for npc in game.npcs:
		if Guild.guild_of(game,npc).is_empty() and npc.get("class_id")!="warrior":chiefs.append(npc)
		if chiefs.size()==3:break
	if not ck(chiefs.size()==3,"three distinct actual NPC founders"):stop();return
	for chief in chiefs:fixture(chief,1);chief["gold"]=maxi(250,int(chief.gold))
	for i in chiefs.size():
		if not await action(Guild.create(game,chiefs[i],["Лунный союз","Дозор рассвета","Стражи рубежа"][i],true)):stop();return
	var locked:Dictionary=Guild.guild_of(game,chiefs[0]);var closed:Dictionary=Guild.guild_of(game,chiefs[1]);var opened:Dictionary=Guild.guild_of(game,chiefs[2])
	if not await action(Guild.set_recruit_policy(game,chiefs[0],Guild.capacity(locked),"mass",true,20)) or not await action(Guild.set_recruit_policy(game,chiefs[1],Guild.capacity(closed),"mass",false,1)) or not await action(Guild.set_recruit_policy(game,chiefs[2],Guild.capacity(opened),"mass",true,1)):stop();return
	if not ck(not Guild.admission_status(game,game.player,locked).eligible and Guild.admission_status(game,game.player,closed).eligible and Guild.admission_status(game,game.player,opened).eligible,"canonical recruitment gates: level blocked, closed eligible, open eligible"):stop();return
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene
	if not await pointer(ui.nav_buttons.get("guilds")) or not await inspect(locked):stop();return
	var blocked:Control=meta(ui.center,"guild_public_recruit_action",locked.id)
	if not ck(is_instance_valid(blocked) and blocked.disabled and blocked.tooltip_text==Guild.admission_status(game,game.player,locked).reason,"exact canonical level gate appears in public profile"):stop();return
	if not await pointer(blocked,false) or not ck(active_id().is_empty(),"blocked route starts no activity"):stop();return
	if not await capture("level-gate"):stop();return
	if not await inspect(closed):stop();return
	var apply:Control=meta(ui.center,"guild_public_recruit_action",closed.id)
	if not ck(is_instance_valid(apply) and not apply.disabled and apply.text=="Подать заявку","closed guild direct actual application control"):stop();return
	if not await pointer(apply):stop();return
	var id:String=active_id()
	if not ck(await settle(id) and saved_receipt(id,"guild_apply") and Guild.guild_of(game,game.player).is_empty() and Guild._find_request(closed.applications,"player")>=0,"exact durable pending application, not membership"):stop();return
	await refresh()
	if not ck(ui.guild_ui.public_guild_id==closed.id and meta(ui.center,"guild_public_recruit_action",closed.id).disabled and meta(ui.center,"guild_public_recruit_status",closed.id).text.contains("ожидает"),"retains inspected guild and shows pending state"):stop();return
	ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"native pending profile width")
	if not await capture("pending-application"):stop();return
	if not await inspect(opened):stop();return
	var direct:Control=meta(ui.center,"guild_public_recruit_action",opened.id)
	if not ck(not direct.disabled and direct.text=="Вступить","open guild direct join shown before authentic invite"):stop();return
	var previous:String=ui.guild_ui.public_signature()
	if not await action(Guild.invite(game,chiefs[2],"player")):stop();return
	if not ck(previous!=ui.guild_ui.public_signature(),"new active invitation changes live public signature"):stop();return
	await refresh();var invite:Control=meta(ui.center,"guild_public_recruit_action",opened.id)
	if not ck(not invite.disabled and invite.text=="Принять приглашение","authentic invitation replaces ordinary apply route"):stop();return
	if not await capture("active-invitation"):stop();return
	# A real policy change may invalidate an otherwise live invitation.
	if not await action(Guild.set_recruit_policy(game,chiefs[2],Guild.capacity(opened),"mass",true,20)):stop();return
	await refresh();invite=meta(ui.center,"guild_public_recruit_action",opened.id)
	if not ck(invite.disabled and invite.tooltip_text==Guild.career_snapshot(game,game.player,opened.id).invite_reason,"real stricter policy invalidates invite acceptance"):stop();return
	if not await pointer(invite,false) or not ck(active_id().is_empty(),"invalidated invite does not reserve anything"):stop();return
	if not await action(Guild.set_recruit_policy(game,chiefs[2],Guild.capacity(opened),"mass",true,1)):stop();return
	await refresh();invite=meta(ui.center,"guild_public_recruit_action",opened.id)
	if not await pointer(invite):stop();return
	id=active_id()
	if not ck(not id.is_empty() and Guild.guild_of(game,game.player).is_empty(),"queue not premature membership"):stop();return
	if not ck(await settle(id) and saved_receipt(id,"guild_join") and Guild.guild_of(game,game.player).get("id")==opened.id and Guild._find_request(closed.applications,"player")<0,"exact durable invitation acceptance, previous request cleared"):stop();return
	await refresh()
	if not ck(ui.guild_ui.public_guild_id.is_empty() and not ui.guild_ui.browse_mode and meta(ui.center,"guild_member_row","player")!=null and meta(ui.center,"guild_own_leader_summary")!=null,"only true membership routes to own roster"):stop();return
	ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"native own roster width")
	if not await capture("own-guild"):stop();return
	# Verify the other actual direct-join route independently, after a real
	# voluntary departure and real relaxation of the previously blocked policy.
	if not await action(game.guild_leave()) or not await action(Guild.set_recruit_policy(game,chiefs[0],Guild.capacity(locked),"mass",true,1)):stop();return
	await refresh()
	if not await inspect(locked):stop();return
	direct=meta(ui.center,"guild_public_recruit_action",locked.id)
	if not ck(not direct.disabled and direct.text=="Вступить","previously blocked guild now has real open join control"):stop();return
	if not await pointer(direct):stop();return
	id=active_id()
	if not ck(await settle(id) and saved_receipt(id,"guild_apply") and Guild.guild_of(game,game.player).get("id")==locked.id,"ordinary direct open join has distinct canonical saved receipt"):stop();return
	await refresh()
	ck(ui.guild_ui.public_guild_id.is_empty() and not ui.guild_ui.browse_mode and meta(ui.center,"guild_member_row","player")!=null,"ordinary direct join routes to newly owned roster")
	stop()
