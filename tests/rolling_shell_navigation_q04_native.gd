extends "res://tests/beta11_native_visual_qa.gd"
## Actual Main, real mouse/key input and isolated fixture; no player's save.
## Presentation-only pending lock fixture is explicitly marked below.

func expect_route(tab:String, primary:String, group:String, suffix:String="")->bool:
	var pressed:Array=ui.nav_buttons.keys().filter(func(k):return ui.nav_buttons[k].button_pressed)
	var caption:Label=ui.nav_group_labels.get(group)
	var expected:String=group+("  /  "+suffix if not suffix.is_empty() else "")
	var ok:=check(ui.current_tab==tab and pressed==[primary],"screen "+tab+" exactly one active anchor "+primary+" (actual "+str(pressed)+")")
	if not check(is_instance_valid(caption) and caption.text==expected and caption.get_theme_color("font_color")==ui.TEAL,"visible breadcrumb "+expected):return false
	var font:Font=caption.get_theme_font("font")
	check(font.get_string_size(caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,caption.get_theme_font_size("font_size")).x<=caption.size.x+1,"breadcrumb fully fits "+expected)
	for key in ui.nav_buttons:
		var button:Button=ui.nav_buttons[key]
		if not check(ui.shell_nav.get_global_rect().encloses(button.get_global_rect()) and root.get_visible_rect().encloses(button.get_global_rect()),"visible nav target "+key):ok=false
	return ok

func keypress(code:Key)->void:
	for down in [true,false]:
		var ev:=InputEventKey.new();ev.keycode=code;ev.pressed=down
		root.push_input(ev,true);await frames(2)

func exercise(size:Vector2i)->void:
	await _resize(size)
	if not await _nav("city"):return
	expect_route("city","city","МИР")
	if not await press(find_button(ui.center,"Календарь"),"actual city calendar"):return
	expect_route("calendar","city","МИР","КАЛЕНДАРЬ")
	await _raw("01-calendar")
	if not await _nav("city"):return
	check(root.gui_get_focus_owner()==ui.nav_buttons["city"],"actual mouse focus on city")
	await keypress(KEY_RIGHT)
	check(root.gui_get_focus_owner()==ui.nav_buttons["hero"] and ui.current_tab=="city","arrow moves focus, not route")
	await _raw("02-keyboard-focus")
	await keypress(KEY_ENTER)
	expect_route("hero","hero","МИР")
	if not await press(find_button(ui.center,"Статистика боёв"),"actual own combat statistics"):return
	expect_route("stats","hero","МИР","СТАТИСТИКА")
	if not await press(find_button(ui.center,"Отчёты и повторы"),"actual reports archive"):return
	expect_route("battle_reports","hero","МИР","ОТЧЁТЫ БОЁВ")
	if not await press(find_button(ui.center,"‹ Назад"),"actual archive return"):return
	expect_route("stats","hero","МИР","СТАТИСТИКА")
	if not await _nav("ranking"):return
	var history:Button=null
	for item in metanodes(ui.center,"rank_history_id"):
		if item.get_meta("rank_history_id")!="player":history=item;break
	if not check(is_instance_valid(history),"actual NPC history target"):return
	var actor_id:String=str(history.get_meta("rank_history_id"))
	if not await press(history,"ranked NPC history"):return
	expect_route("history","ranking","СООБЩЕСТВО","ИСТОРИЯ БОЁВ")
	check(ui.history_actor_id==actor_id and ui.history_filter=="arena" and ui.profile_detail_parent.get("actor")==actor_id,"real actor and history filter/return retained")
	await _raw("03-nested-history")
	if not await press(find_button(ui.center,"Профиль"),"return exact actor's profile"):return
	expect_route("profile","ranking","СООБЩЕСТВО","ПРОФИЛЬ")
	check(ui.selected_profile==actor_id,"actual original NPC profile")
	if not await press(find_button(ui.center,"Статистика боёв"),"actual NPC statistics"):return
	expect_route("stats","ranking","СООБЩЕСТВО","СТАТИСТИКА")
	await _raw("04-nested-statistics")
	# Explicit UI guard fixture: mark Game's real pending status while frozen.
	# This exercises the actual first pointer, not a claim about disk failure.
	ui.refresh_timer.stop();game._activity_unsaved={"generation":0}
	check(game.activity_status().get("pending_save",false),"real pending status fixture active")
	var retained:Node=ui.center.get_child(0)
	if await press(ui.nav_buttons.get("city"),"rejected navigation under pending save"):
		expect_route("stats","ranking","СООБЩЕСТВО","СТАТИСТИКА")
		check(is_instance_valid(retained) and retained.get_parent()==ui.center,"no false route or replaced content")
		await _raw("05-pending-navigation")
	game._activity_unsaved.clear();ui.refresh_timer.start()
	if not await _nav("arena"):return
	if not await press(find_button(ui.center,"Все сражения арены"),"actual arena history"):return
	expect_route("history","arena","СРАЖЕНИЯ","ИСТОРИЯ БОЁВ")
	if not await press(find_button(ui.center,"‹ К арене"),"actual return to arena"):return
	expect_route("arena","arena","СРАЖЕНИЯ")
	# Every primary destination uses same truthful selection; no gameplay action.
	if not await _nav("city"):return
	for primary in ["inventory","dungeon","tower","boss","shop","auction","packs","donation","vip","guilds","seasons","party","chat"]:
		if not await _nav(primary):return
		expect_route(primary,primary,str(ui.nav_group_by_tab[primary]))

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
	game.save_path="user://q04_shell_isolated.save"
	if not check(game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new solo NPC world"):
		quit(1);return
	game.set_speed(0)
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):
		quit(1);return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	var before:Array=[game.rng.state,game.player.get("gold"),game.player.get("xp"),game.player.get("equipment").duplicate(true),game.activity_data.get("receipts",[]).size()]
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await exercise(size)
	check(before==[game.rng.state,game.player.get("gold"),game.player.get("xp"),game.player.get("equipment"),game.activity_data.get("receipts",[]).size()] and not FileAccess.file_exists(game.save_path),"navigation never spends RNG, gold, XP, gear or creates receipts/save")
	check(image_count==10,"all ten native PNG originals")
	print("ROLLING_SHELL_Q04_NATIVE ","PASS" if failures==0 else "FAIL"," checks=",checks," clicks=",clicks," failures=",failures," images=",image_count)
	quit(0 if failures==0 else 1)
