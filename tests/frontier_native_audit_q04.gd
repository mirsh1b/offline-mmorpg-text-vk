extends "res://tests/beta11_native_visual_qa.gd"
## Capture baseline and candidate through the same actual Main/viewport routes.
## QA-only room; never run against an existing player save.
const NAV_ROUTES := ["city","hero","inventory","dungeon","tower","arena","boss","shop","vip","packs","auction","guilds","party","chat","ranking","seasons"]
var use_pixels := true
var manifest: Array = []
var requested_size := Vector2i(1920,1080)
var driver_name := ""

func capture_current(id: String) -> void:
	await frames(5)
	var clip := Rect2()
	var minimum := Vector2.ZERO
	if is_instance_valid(ui.center_scroll) and ui.center_scroll.is_visible_in_tree():
		clip = ui.center_scroll.get_global_rect()
		minimum = ui.center.get_combined_minimum_size()
	if use_pixels:
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		if not check(img != null and img.get_size() == requested_size,"exact unedited native screenshot "+id): return
		if not check(img.save_png(capture_dir.path_join(id+".png")) == OK,"persist raw PNG "+id): return
	manifest.append({"screen":id,"route":ui.current_tab,"center_origin":[clip.position.x,clip.position.y],"center_view":[clip.size.x,clip.size.y],"content_minimum":[minimum.x,minimum.y]})
	print("FRONTIER_SCREEN ",id," native=",use_pixels," view=",clip," min=",minimum)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="): capture_dir = arg.trim_prefix("--capture-dir=")
		if arg.begins_with("--source-sha="): source_sha = arg.trim_prefix("--source-sha=")
		if arg=="--size=1600x900": requested_size=Vector2i(1600,900)
		if arg=="--structure-only": use_pixels=false
	var xdg := OS.get_environment("XDG_DATA_HOME")
	if not check(xdg.is_absolute_path() and xdg.contains("frontier-q04-") and OS.get_user_data_dir().begins_with(xdg+"/"),"isolated throwaway data only"):
		quit(2); return
	driver_name = DisplayServer.get_name()
	if not check(not use_pixels or driver_name!="headless","native renderer required for image evidence"): quit(2); return
	if not check(capture_dir.is_absolute_path() and source_sha.length()==40,"source and output required"): quit(2); return
	DirAccess.make_dir_recursive_absolute(capture_dir)
	game=root.get_node("Game"); game.set_process(false);game.activity_worker_count=1; game.save_enabled=false
	game.save_path="user://frontier_q04_single_use.save"
	resolution=requested_size;root.size=requested_size;label="%dx%d"%[requested_size.x,requested_size.y]
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(6)
	await capture_current("creation")
	if not check(game.player.is_empty() and game.create_character("Искатель",0,"warrior","Рубеж", "f2p",928137).get("ok",false),"new seeded F2P world"): quit(2);return
	game.set_speed(0);await frames(5);ui._close_modal();await frames(3)
	check(game.npcs.size()==1000,"1000 world records")
	# Explicit fixture supplies owned inventory rarities through the game's item generator;
	# never equip them for the hero/creation shots. The shop and wallet are real F2P.
	_inventory_fixture()
	var lot:=_npc_lot(0,250)
	check(not lot.is_empty(),"one real QA seller listing by canonical market path")
	for route: String in NAV_ROUTES:
		if not await _nav(route): continue
		await capture_current(route)
		match route:
			"city":
				if await press(find_button(ui.center,"Календарь"),"open actual calendar"):
					check(ui.current_tab=="calendar","calendar selected");await capture_current("calendar")
				if await _nav("city"):
					var journal:=find_button(ui,"Все записи")
					if journal!=null and await press(journal,"open actual chronicle"):
						check(ui.current_tab=="chronicle","chronicle selected");await capture_current("chronicle")
			"dungeon":
				var mine_name:=str(ui.Combat.dungeons()[1].name)
				if await press(find_button(ui.center,mine_name),"select authored mine atlas"):
					var lands:=metanodes(ui.center,"dungeon_region")
					check(lands.size()==1 and lands[0].get_meta("dungeon_region")=="mine","current mine artwork is genuine");await capture_current("dungeon-mine")
			"chat":
				if await press(find_button(ui.center,"Гильдия"),"view own guild channel"):
					check(metanodes(ui.center,"social_chat_empty").size()==1,"unaffiliated hero sees no invented messages");await capture_current("chat-guild-empty")
			"arena":
				if await press(find_button(ui.center,"5×5 · команда"),"open team arena tab"):await capture_current("arena-team")
			"guilds":
				var rosters:=metanodes(ui.center,"guild_directory_row")
				if not rosters.is_empty():
					var roster_button:=find_button(rosters[0],"Открыть состав")
					if roster_button!=null and await press(roster_button,"open actual public guild members"):
						await capture_current("guild-public")
			"ranking":
				var portraits:=find_button(ui.center,"Портреты")
				if portraits!=null and await press(portraits,"open ranking portraits"): await capture_current("ranking-portraits")
			"auction":
				var sell:=find_button(ui.center,"Выставить предмет")
				if sell!=null and await press(sell,"open own item sales catalogue"):await capture_current("auction-sell")
			"hero":
				var compare:=find_button(ui.center,"Рассмотреть облик")
				if compare!=null and await press(compare,"inspect current novice appearance"):
					await capture_current("hero-inspector")
					await press(find_button(ui.modal,"Закрыть"),"close real appearance inspector")
				if await press(find_button(ui.center,"Сравнить 7 обликов"),"scroll actual owned/current vs seven examples"):
					await capture_current("hero-gallery")
	var out:=FileAccess.open(capture_dir.path_join("manifest.json"),FileAccess.WRITE)
	if out!=null:
		out.store_string(JSON.stringify({"source":source_sha,"size":[requested_size.x,requested_size.y],"native":use_pixels,"driver":driver_name,"seed":928137,"checks":checks,"clicks":clicks,"failures":failures,"screens":manifest},"\t"))
		out.close()
	check(manifest.size()>=17,"all core pages captured")
	print("FRONTIER_AUDIT_END source=",source_sha," size=",requested_size," native=",use_pixels," checks=",checks," clicks=",clicks," failures=",failures," images=",manifest.size())
	quit(0 if failures==0 else 1)
