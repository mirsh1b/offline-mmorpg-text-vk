extends "res://tests/beta11_native_visual_qa.gd"
## Matching before/after actual Main, native pointer routes and exact state.
## Pilot covers persistent shell, city workspace and dense Elo ladder.
var baseline:bool=false
var require_forged:bool=false

func fits(label_node:Label)->bool:
	return label_node.get_theme_font("font").get_string_size(label_node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label_node.get_theme_font_size("font_size")).x<=label_node.size.x+1

func audit_shell()->void:
	for key in ["hero","gold","crystals","vip","power","power_caption","energy","online","clock"]:
		var value:Label=ui.header_labels[key]
		check(ui.shell_top.get_global_rect().encloses(value.get_global_rect()) and root.get_visible_rect().encloses(value.get_global_rect()) and fits(value) and value.tooltip_text.contains(value.text),"readable exact persistent header "+key)
	for key in ui.nav_buttons:
		var button:Button=ui.nav_buttons[key]
		check(ui.shell_nav.get_global_rect().encloses(button.get_global_rect()) and root.get_visible_rect().encloses(button.get_global_rect()) and button.tooltip_text!="","actual fully visible nav "+key)
	check(ui.nav_buttons.values().filter(func(b):return b.button_pressed).size()==1,"exactly one real active destination")
	check(ui.header_labels.hero.text==game.player["nick"] and ui.header_labels.gold.text==ui._fmt(game.player["gold"]) and ui.header_labels.crystals.text==ui._fmt(game.player["crystals"]),"actual stored identity/currencies")

func clock_button(node:Node)->Button:
	if node is Button and node.tooltip_text=="Открыть общий игровой календарь":return node
	for c in node.get_children():
		var found:Button=clock_button(c)
		if found!=null:return found
	return null

func actual_row(id:String)->Control:
	for row in metanodes(ui.center,"rank_actor_id"):
		if row.get_meta("rank_actor_id")==id:return row
	return null

func exercise(size:Vector2i)->void:
	await _resize(size)
	if not await _nav("city"):return
	audit_shell()
	var tiles:Array=metanodes(ui.center,"city_activity_route")
	check(tiles.size()==6 and tiles.map(func(n):return n.get_meta("city_activity_route"))==["dungeon","arena","tower","packs","shop","boss"],"six exact actual city destinations")
	for tile in tiles:check(ui.center_scroll.get_global_rect().encloses(tile.get_global_rect()),"visible city route "+str(tile.get_meta("city_activity_route")))
	if not baseline:
		var titles:Array=metanodes(ui.center,"premium_tile_title")
		check(titles.size()==6,"six native editorial title labels")
		for title in titles:check(fits(title) and ui.center_scroll.get_global_rect().encloses(title.get_global_rect()),"fully readable native title "+title.text)
		check(ui.shell_top.get_theme_stylebox("panel") is StyleBoxTexture and ui.shell_nav.get_theme_stylebox("panel") is StyleBoxTexture and ui.nav_buttons.city.get_theme_stylebox("pressed") is StyleBoxTexture,"native scalable slate materials mounted")
		if require_forged:
			check(ui.shell_top.get_meta("premium_forged_header",false) and metanodes(ui.center,"premium_forged_art").size()==1 and metanodes(ui.center,"premium_forged_divider").size()==1,"exact authored decorative assets mounted only in major header/banner/divider")
	var slots:Array=metanodes(ui.left,"city_worn_slot")
	check(slots.size()==7,"all real equipped slot controls")
	for slot in slots:
		var key:String=str(slot.get_meta("city_worn_slot"))
		check(slot.get_meta("city_worn_id")==str(game.player.get("equipment",{}).get(key,{}).get("id","")),"exact worn item "+key)
	await _raw("01-city")
	if not await press(tiles[0],"actual dungeon tile"):return
	check(ui.current_tab=="dungeon","actual city dungeon route")
	if not await _nav("city"):return
	slots=metanodes(ui.left,"city_worn_slot")
	if not await press(slots[0],"actual equipped item opens hero"):return
	check(ui.current_tab=="hero","actual worn item hero route")
	if not await _nav("ranking"):return
	if not await press(find_button(ui.center,"Арена"),"actual career Elo table"):return
	audit_shell()
	var board:Array=game.leaderboard("rating",1001)
	var rows:Array=metanodes(ui.center,"rank_actor_id")
	check(rows.size()==ui.RANK_PAGE_SIZE,"real full page, no removed rows")
	for index in rows.size():
		var row:Control=rows[index]
		var a:Dictionary=board[index]
		var metrics:Array=metanodes(row,"rank_metric_key")
		check(row.get_meta("rank_actor_id")==a["id"] and row.get_meta("rank_place")==index+1 and metrics.size()==1 and metrics[0].text==ui._fmt(a["rating"]) and find_button(row,"История")!=null and find_button(row,"Профиль")!=null,"canonical rank / Elo / history / profile row "+str(index+1))
	await _raw("02-rating")
	if not baseline:
		var first_id:String=str(board[0]["id"])
		if not await press(find_button(rows[0],"История"),"real ranked actor history link"):return
		if not check(ui.current_tab=="history" and ui.history_actor_id==first_id and ui.history_filter=="arena","actual unchanged exact arena history"):return
		if not await press(find_button(ui.center,"Профиль"),"real same actor profile return"):return
		if not check(ui.current_tab=="profile" and ui.selected_profile==first_id,"actual unchanged profile"):return
		if not await press(find_button(ui.center,"‹ Рейтинг"),"real return to ranking"):return
		check(ui.current_tab=="ranking" and ui.ranking_by=="rating","actual table return")
	if not await press(find_button(ui.center,"Моё место"),"actual own rank"):return
	var own:Control=actual_row(str(game.player["id"]))
	check(is_instance_valid(own) and own.has_meta("rank_jump_anchor") and ui.center_scroll.get_global_rect().encloses(own.get_global_rect()),"actual exact own row remains visible")
	await _raw("03-own-rating")
	if not await _nav("city"):return
	var clock:Button=clock_button(ui.shell_top)
	if not await press(clock,"actual header calendar"):return
	check(ui.current_tab=="calendar" and ui.nav_buttons.city.button_pressed and ui.nav_group_labels["МИР"].text.contains("КАЛЕНДАРЬ"),"existing exact breadcrumb context")

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
		if arg=="--baseline":baseline=true
		if arg=="--require-forged-art":require_forged=true
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/") and capture_dir.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"isolated native display/profile"):
		quit(2);return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):
		quit(2);return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1;game.save_path="user://q04_premium_pilot.save"
	if not check(game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new solo NPC world"):
		quit(2);return
	game.set_speed(0);game.advance_minutes(30,false)
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):
		quit(2);return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	var before:String=W.digest([game.player,game.npcs,game.season_state,game.activity_data,game.rng.state])
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await exercise(size)
	check(before==W.digest([game.player,game.npcs,game.season_state,game.activity_data,game.rng.state]) and not FileAccess.file_exists(game.save_path),"navigation never alters ranks/season/NPCs/RNG/resources")
	check(image_count==6,"six matching native originals")
	print("PREMIUM_PILOT_Q04_NATIVE ","PASS" if failures==0 else "FAIL"," baseline=",baseline," checks=",checks," clicks=",clicks," failures=",failures," images=",image_count)
	quit(0 if failures==0 else 1)
