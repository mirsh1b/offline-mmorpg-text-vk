extends "res://tests/post_beta_guild_chat_pointer_qa.gd"
## Focused real Main checks, no actual player save. Reuse existing canonical
## QA availability fixture, actual guild joins and world chat emission. This
## is not a native raster proof; that is the consolidated integration run.

func _nodes(node:Node,key:String)->Array:
	var out:Array=[]
	if node is Control and node.is_visible_in_tree() and node.has_meta(key):out.append(node)
	for child in node.get_children():out.append_array(_nodes(child,key))
	return out

func _search_rank(res:Vector2i)->bool:
	root.size=res;label="%dx%d"%[res.x,res.y];await frames(5)
	if not await press(ui.nav_buttons.get("ranking"),"open actual ranking"):return false
	var source:Array=game.leaderboard(ui.ranking_by,game.npcs.size()+1)
	var exact:Array=source.filter(func(a):return a.get("id")=="player")
	if not check(exact.size()==1,"unique actual leaderboard player"):return false
	var expected:int=source.find(exact[0])+1
	var before:String=W.digest([game.player,game.guilds,game.rng.state,game.chat])
	var input:LineEdit=find_input(ui.center,"Поиск по нику")
	if not check(is_instance_valid(input),"native leaderboard search field"):return false
	input.text=str(exact[0].get("nick",""))
	if not await press(find_button(ui.center,"Найти"),"search exact actual player nick"):return false
	var own:Array=_nodes(ui.center,"ranking_own_place")
	var rows:Array=_nodes(ui.center,"rank_actor_id")
	if not check(own.size()==1 and int(own[0].get_meta("ranking_own_place"))==expected and rows.size()==1 and rows[0].get_meta("rank_actor_id")=="player","exact rank retained when filtered to player"):return false
	if not await press(find_button(ui.center,"Моё место"),"return to actual page around own rank"):return false
	check(ui.ranking_query.is_empty() and ui.ranking_page==(expected-1)/ui.RANK_PAGE_SIZE,"native own place selects actual page")
	check(W.digest([game.player,game.guilds,game.rng.state,game.chat])==before,"search, rank and page remain read-only")
	return true

func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated test data namespace"):quit(1);return
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=true
	game.save_path="user://beta11_social_c06_%d.save"%OS.get_process_id()
	if not check(game.player.is_empty() and game.create_character("QA Social Exact",0,"warrior","QA Social World","f2p",809217).get("ok",false) and game.npcs.size()==1000,"actual new isolated 1000 NPC world"):quit(1);return
	game.set_speed(0)
	var candidates:Array=game.guilds.filter(func(g):return bool(g.get("open",false)) and int(g.get("min_level",1))<=int(game.player.get("level",1)) and G.capacity(g)>=4 and g.get("members",[]).size()<G.capacity(g))
	if not check(not candidates.is_empty(),"actual open guild available"):quit(1);return
	var guild:Dictionary=candidates.front();var gid:String=str(guild.get("id",""))
	if not _populate(guild):quit(1);return
	game.save_enabled=true
	if not _settle(game.guild_apply(gid)):quit(1);return
	if not _advance(S.now_ms(game)+12000):quit(1);return
	var speaker_id:String=str(guild["members"][1])
	var private_source:Dictionary=_row(guild,speaker_id)
	if not check(not private_source.is_empty() and game.chat_entry_visible(private_source,"Гильдия"),"actual guild source emitted in current tenure"):quit(1);return
	root.size=Vector2i(1920,1080)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(6);ui._close_modal()
	for res in [Vector2i(1920,1080),Vector2i(1600,900)]:
		if not await _search_rank(res):quit(1);return
		if not await press(ui.nav_buttons.get("guilds"),"actual own guild workspace"):quit(1);return
		var rows:Array=_nodes(ui.center,"guild_member_row")
		var actual:Array=G.members(game,gid).map(func(a):return str(a.get("id","")))
		if not check(rows.size()==actual.size() and rows.all(func(row):return row.get_meta("guild_member_row") in actual),"real own guild roster complete, no filler"):quit(1);return
		var leader:Array=_nodes(ui.center,"guild_own_leader_summary")
		var chief:Dictionary=game.get_actor(str(guild.get("leader_id","")))
		check(leader.size()==1 and leader[0].text=="· ур. %d · ГС %s"%[chief.get("level",1),ui._fmt(ui._gear_score(chief))],"real leader level and GS preserved")
		check(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"own guild no horizontal overflow")
	if not await press(ui.nav_buttons.get("chat"),"actual full chat") or not await press(find_button(ui.center,"Гильдия"),"open authorized private channel"):quit(1);return
	var sources:Array=_nodes(ui.center,"social_chat_row").filter(func(row):return row.get_meta("social_chat_row")==speaker_id and contains_text(row,str(private_source["text"])))
	if not check(sources.size()==1,"exact current authorized source card"):quit(1);return
	if not await press(find_button(sources[0],"Действия"),"select actual private context"):quit(1);return
	check(ui.chat_ui.selected_context==private_source and ui.chat_ui.selected_target==speaker_id and contains_text(ui.center,str(private_source["text"])),"selected native context is exact private source")
	check(not game.chat_entry_visible(private_source,"Мир"),"private source never authorized in public")
	if not await press(find_button(ui.center,"Мир"),"switch to public channel"):quit(1);return
	check(ui.chat_ui.selected_context.is_empty() and not contains_text(ui.center,str(private_source["text"])),"public view contains no old private source")
	if not await press(find_button(ui.center,"Гильдия"),"return to current private tenure"):quit(1);return
	if not _settle(game.guild_leave()):quit(1);return
	ui.chat_ui.refresh(true);ui._render_center(true);await frames(4)
	check(not game.chat_entry_visible(private_source,"Гильдия") and ui.chat_ui.selected_context.is_empty() and not contains_text(ui.center,str(private_source["text"])),"canonical leave revokes previous private row")
	print("BETA11_SOCIAL_C06 ","PASS" if failures==0 else "FAIL"," checks=",checks," clicks=",clicks," failures=",failures)
	quit(0 if failures==0 else 1)
