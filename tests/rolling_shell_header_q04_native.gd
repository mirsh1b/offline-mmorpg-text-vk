extends "res://tests/beta11_native_visual_qa.gd"
## Actual render and native header routes, isolated save-free fixture.

func fits(label_node:Label)->bool:
	var font:Font=label_node.get_theme_font("font")
	var text_width:float=font.get_string_size(label_node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label_node.get_theme_font_size("font_size")).x
	print("HUD_VALUE ",label_node.text," width=",text_width," available=",label_node.size.x)
	return text_width<=label_node.size.x+1

func check_controls(node:Node)->void:
	if node is Button and node.is_visible_in_tree():
		check(ui.shell_top.get_global_rect().encloses(node.get_global_rect()) and root.get_visible_rect().encloses(node.get_global_rect()),"visible header control "+node.text)
	for child in node.get_children():check_controls(child)

func find_clock(node:Node)->Button:
	if node is Button and node.tooltip_text=="Открыть общий игровой календарь":return node
	for child in node.get_children():
		var button:Button=find_clock(child)
		if button!=null:return button
	return null

func check_values()->void:
	for key in ["hero","gold","crystals","vip","power","power_caption","energy","online","clock"]:
		var value:Label=ui.header_labels[key]
		check(value.is_visible_in_tree() and root.get_visible_rect().encloses(value.get_global_rect()) and ui.shell_top.get_global_rect().encloses(value.get_global_rect()),"visible header label "+key)
		check(fits(value),"ordinary exact value untruncated "+key)
		check(value.mouse_filter==Control.MOUSE_FILTER_PASS and value.tooltip_text.contains(value.text),"exact full-value hover "+key)
	check(ui.header_labels.hero.text==game.player["nick"] and ui.header_labels.gold.text==ui._fmt(game.player["gold"]) and ui.header_labels.crystals.text==ui._fmt(game.player["crystals"]),"exact identity and currencies")
	check(ui.header_labels.power.tooltip_text.contains("Не гарантия победы") and ui.header_labels.power_caption.tooltip_text.contains("Вещи в сумке не учитываются"),"original GS and power help retained")
	check_controls(ui.shell_top)

func exercise(size:Vector2i)->void:
	await _resize(size)
	if not await _nav("city"):return
	check_values();await _raw("01-header-city")
	# Explicit larger-value UI fixture only (not progression): exact hover
	# must survive legitimate large wallets and the longest allowed nick.
	var old_nick:String=game.player["nick"];var old_gold:int=game.player["gold"];var old_crystals:int=game.player["crystals"]
	game.player["nick"]="ДлинныйНикГерояРубежа_24"
	game.player["gold"]=1234567;game.player["crystals"]=123456
	ui._refresh_live();await frames(3)
	for key in ["hero","gold","crystals"]:
		var value:Label=ui.header_labels[key]
		check(value.tooltip_text.contains(value.text) and value.mouse_filter==Control.MOUSE_FILTER_PASS,"large value exact fallback "+key)
		if key!="hero":check(fits(value),"ordinary large currency still readable "+key)
	check(ui.header_labels.hero.text==game.player["nick"] and ui.header_labels.hero.tooltip_text.contains(game.player["nick"]),"long exact nickname retained in label and hover")
	game.player["nick"]=old_nick;game.player["gold"]=old_gold;game.player["crystals"]=old_crystals;ui._refresh_live();await frames(3)
	var clock:Button=find_clock(ui.shell_top)
	if not await press(clock,"actual header clock opens calendar"):return
	check(ui.current_tab=="calendar" and ui.nav_buttons.city.button_pressed and ui.nav_group_labels["МИР"].text.contains("КАЛЕНДАРЬ"),"actual calendar route from compact header")
	if not await press(ui.header_labels["speed_5"],"actual world ×5 speed"):return
	check(game.time_scale==5 and ui.header_labels["speed_5"].button_pressed,"exact world speed control retained")
	if not await press(ui.header_labels["speed_0"],"actual world pause"):return
	check(game.time_scale==0 and ui.header_labels["speed_0"].button_pressed,"exact world pause retained")
	check_values();await _raw("02-header-calendar")

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/") and capture_dir.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"isolated native display/profile"):
		quit(1);return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):
		quit(1);return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1
	game.save_path="user://q04_header_isolated.save"
	if not check(game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new solo NPC world"):
		quit(1);return
	game.set_speed(0)
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):
		quit(1);return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	var before:Array=[game.rng.state,game.player.get("nick"),game.player.get("gold"),game.player.get("xp"),game.player.get("crystals"),game.player.get("equipment").duplicate(true),game.activity_data.get("receipts",[]).size()]
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await exercise(size)
	check(before==[game.rng.state,game.player.get("nick"),game.player.get("gold"),game.player.get("xp"),game.player.get("crystals"),game.player.get("equipment"),game.activity_data.get("receipts",[]).size()] and not FileAccess.file_exists(game.save_path),"navigation never spends RNG or resources; fixture restored and no save/receipt")
	check(image_count==4,"four native originals")
	print("ROLLING_SHELL_HEADER_Q04_NATIVE ","PASS" if failures==0 else "FAIL"," checks=",checks," clicks=",clicks," failures=",failures," images=",image_count)
	quit(0 if failures==0 else 1)
