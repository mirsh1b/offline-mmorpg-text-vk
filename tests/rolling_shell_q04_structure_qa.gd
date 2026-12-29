extends "res://tests/beta11_native_visual_qa.gd"
## Official headless-compatible structural gate. Fresh Game + actual Main and
## viewport pointer/key routes; no pixel capture or native-rendering claims.

func anchor(tab:String,primary:String,group:String,detail:String="")->bool:
	var selected:Array=ui.nav_buttons.keys().filter(func(k):return ui.nav_buttons[k].button_pressed)
	return check(ui.current_tab==tab and selected==[primary] and ui.nav_group_labels[group].text==group+("  /  "+detail if not detail.is_empty() else ""),"truthful shell route "+tab+" / "+primary)

func header_values()->void:
	for key in ["hero","gold","crystals","vip","power","power_caption","energy","online","clock"]:
		var value:Label=ui.header_labels[key]
		check(value.is_visible_in_tree() and value.mouse_filter==Control.MOUSE_FILTER_PASS and value.tooltip_text.contains(value.text),"complete exact header hover "+key)
		var text_width:float=value.get_theme_font("font").get_string_size(value.text,HORIZONTAL_ALIGNMENT_LEFT,-1,value.get_theme_font_size("font_size")).x
		check(text_width<=value.size.x+1,"actual logical label width fits "+key)
	check(ui.header_labels.hero.text==game.player["nick"] and ui.header_labels.gold.text==ui._fmt(game.player["gold"]) and ui.header_labels.crystals.text==ui._fmt(game.player["crystals"]),"exact identity and currencies")
	check(ui.header_labels.power.tooltip_text.contains("Не гарантия победы") and ui.header_labels.power_caption.tooltip_text.contains("Вещи в сумке не учитываются"),"original GS/power explanation retained")

func city_worn()->void:
	var rows:Array=metanodes(ui.left,"city_worn_slot")
	check(rows.size()==7,"all seven worn city rows")
	for row in rows:
		var slot:String=str(row.get_meta("city_worn_slot"))
		var item:Dictionary=game.player["equipment"].get(slot,{})
		var names:Array=metanodes(row,"city_worn_name")
		var grades:Array=metanodes(row,"city_worn_grade")
		var grade:String=ui.SLOT_NAMES[slot]+" · "+ui._rarity_name(ui._rarity(item))+" · +%d"%int(item.get("upgrade",0))
		check(row.get_meta("city_worn_id")==str(item.get("id","")) and names.size()==1 and names[0].text==item.get("name") and grades.size()==1 and grades[0].text==grade and row.tooltip_text.begins_with(ui._item_details(item)),"real worn identity and grade "+slot)
		check(ui.left.get_parent().get_global_rect().grow(1).encloses(row.get_global_rect()),"reachable logical gear target "+slot)
	if not rows.is_empty() and await press(rows[0],"actual worn gear shortcut"):
		anchor("hero","hero","МИР")

func route_checks()->void:
	if await _nav("city"):
		header_values()
		await city_worn()
	if await _nav("city") and await press(find_button(ui.center,"Календарь"),"actual city calendar"):
		anchor("calendar","city","МИР","КАЛЕНДАРЬ")
	if await _nav("hero") and await press(find_button(ui.center,"Статистика боёв"),"actual hero stats"):
		anchor("stats","hero","МИР","СТАТИСТИКА")
		if await press(find_button(ui.center,"Отчёты и повторы"),"actual reports archive"):
			anchor("battle_reports","hero","МИР","ОТЧЁТЫ БОЁВ")
			if await press(find_button(ui.center,"‹ Назад"),"actual archive return"):anchor("stats","hero","МИР","СТАТИСТИКА")
	if not await _nav("ranking"):return
	var history:Button=null
	for item in metanodes(ui.center,"rank_history_id"):
		if item.get_meta("rank_history_id")!="player":history=item;break
	if not check(is_instance_valid(history),"actual NPC ranking history target"):return
	var id:String=str(history.get_meta("rank_history_id"))
	if not await press(history,"actual NPC ranked history"):return
	anchor("history","ranking","СООБЩЕСТВО","ИСТОРИЯ БОЁВ")
	check(ui.history_actor_id==id and ui.history_filter=="arena" and ui.profile_detail_parent.get("actor")==id,"exact NPC history identity and return context")
	if not await press(find_button(ui.center,"Профиль"),"actual return to NPC profile"):return
	anchor("profile","ranking","СООБЩЕСТВО","ПРОФИЛЬ")
	check(ui.selected_profile==id,"exact returned NPC identity")
	if not await press(find_button(ui.center,"Статистика боёв"),"actual NPC stats"):return
	anchor("stats","ranking","СООБЩЕСТВО","СТАТИСТИКА")
	# Explicit UI-only fixture for the actual pending-save guard; no disk claim.
	ui.refresh_timer.stop();game._activity_unsaved={"generation":0}
	check(game.activity_status().get("pending_save",false),"actual pending state fixture")
	var old:Node=ui.center.get_child(0)
	if await press(ui.nav_buttons.city,"blocked city navigation"):
		anchor("stats","ranking","СООБЩЕСТВО","СТАТИСТИКА")
		check(old.get_parent()==ui.center,"blocked route retains original content")
	game._activity_unsaved.clear();ui.refresh_timer.start()
	if await _nav("city"):
		check(ui.nav_buttons.city.get_node_or_null(ui.nav_buttons.city.focus_neighbor_right)==ui.nav_buttons.hero,"explicit visual-order focus neighbor")
		var keys:=[KEY_RIGHT,KEY_ENTER]
		for code in keys:
			for down in [true,false]:
				var ev:=InputEventKey.new();ev.keycode=code;ev.pressed=down;root.push_input(ev,true);await frames(2)
			if code==KEY_RIGHT:check(root.gui_get_focus_owner()==ui.nav_buttons.hero and ui.current_tab=="city","arrow focuses without navigating")
		anchor("hero","hero","МИР")

func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated test data"):quit(2);return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):quit(2);return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1;game.save_path="user://q04_structure_isolated.save"
	if not check(game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new solo NPC world"):quit(2);return
	game.set_speed(0);root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):quit(2);return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	var before:Array=[game.rng.state,game.player.get("nick"),game.player.get("gold"),game.player.get("xp"),game.player.get("crystals"),game.player.get("equipment").duplicate(true),game.activity_data.get("receipts",[]).size()]
	await route_checks()
	check(before==[game.rng.state,game.player.get("nick"),game.player.get("gold"),game.player.get("xp"),game.player.get("crystals"),game.player.get("equipment"),game.activity_data.get("receipts",[]).size()] and not FileAccess.file_exists(game.save_path),"navigation never spends RNG/resources or creates save/receipt")
	check(image_count==0,"headless structure gate makes no capture claims")
	print("ROLLING_SHELL_Q04_STRUCTURE ","PASS" if failures==0 else "FAIL"," checks=",checks," clicks=",clicks," failures=",failures," renderer=",DisplayServer.get_name()," captures=",image_count)
	quit(0 if failures==0 else 1)
