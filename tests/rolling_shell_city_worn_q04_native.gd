extends "res://tests/beta11_native_visual_qa.gd"
## Actual standalone Main renderer, authentic starter gear and clearly
## isolated generated rarity/empty-slot presentation fixtures. No save.

func by_slot(root_node:Node,meta:String,slot:String)->Control:
	for node in metanodes(root_node,meta):
		if node.get_meta(meta)==slot:return node
	return null

func fits(label_node:Label)->bool:
	var font:Font=label_node.get_theme_font("font")
	var width:float=font.get_string_size(label_node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label_node.get_theme_font_size("font_size")).x
	print("CITY_WORN_VALUE ",label_node.text," width=",width," available=",label_node.size.x)
	return width<=label_node.size.x+1

func check_cards(ordinary:bool)->void:
	var cards:Array=metanodes(ui.left,"city_worn_slot")
	check(cards.size()==7,"exact seven current worn slots")
	var clip:Rect2=ui.left.get_parent().get_global_rect()
	var prior:Array[Rect2]=[]
	for slot in ui.SLOT_KEYS:
		var item:Dictionary=game.player.get("equipment",{}).get(slot,{})
		var card:Button=by_slot(ui.left,"city_worn_slot",slot)
		if not check(is_instance_valid(card) and card.is_visible_in_tree() and card.get_meta("city_worn_id")==str(item.get("id","")),"exact real worn ID "+slot):continue
		var r:Rect2=card.get_global_rect()
		check(clip.grow(1).encloses(r) and root.get_visible_rect().encloses(r) and prior.all(func(x):return not x.intersects(r)),"nonoverlapping reachable city worn row "+slot)
		prior.append(r)
		var shown_name:Label=by_slot(card,"city_worn_name",slot)
		var grade:Label=by_slot(card,"city_worn_grade",slot)
		var expected:String=ui.SLOT_NAMES[slot]+(" · "+ui._rarity_name(ui._rarity(item))+" · +%d"%int(item.get("upgrade",0)) if not item.is_empty() else "")
		check(is_instance_valid(shown_name) and shown_name.text==str(item.get("name","Пустой слот")) and shown_name.get_theme_color("font_color")== (ui._rarity_color(ui._rarity(item)) if not item.is_empty() else ui.MUTED),"exact current name and rarity "+slot)
		check(is_instance_valid(grade) and grade.text==expected and fits(grade),"visible correct slot/grade/enchant "+slot)
		if ordinary:check(fits(shown_name),"starter gear name no longer ellipsized "+slot)
		check(card.tooltip_text.contains(shown_name.text) or item.is_empty(),"exact hover item name "+slot)
		check(card.accessibility_name.contains(shown_name.text) and card.accessibility_name.contains(expected),"accessible exact row identity "+slot)
		check(card.tooltip_text.contains("Открыть экипировку героя") and (item.is_empty() or card.tooltip_text.begins_with(ui._item_details(item))),"full actual item stats and truthful Hero route "+slot)
	var existing:Button=find_button(ui.left,"Снаряжение героя")
	check(is_instance_valid(existing) and clip.grow(1).encloses(existing.get_global_rect()),"existing complete hero CTA remains within visible city sidebar")
	var final_stat:Label=exact_label(ui.left,"Вампиризм")
	check(contains_text(ui.left,"ХАРАКТЕРИСТИКИ") and is_instance_valid(final_stat) and clip.grow(1).encloses(final_stat.get_global_rect()),"existing nine stat rows retained with last row visible")

func keypress(code:Key)->void:
	for down in [true,false]:
		var ev:=InputEventKey.new();ev.keycode=code;ev.pressed=down;root.push_input(ev,true);await frames(2)

func exercise(size:Vector2i)->void:
	await _resize(size)
	if not await _nav("city"):return
	check_cards(true);await _raw("01-city-worn-starter")
	var shortcut:Button=by_slot(ui.left,"city_worn_slot","weapon")
	if not await press(shortcut,"actual equipped weapon row opens Hero"):return
	check(ui.current_tab=="hero" and ui.nav_buttons.hero.button_pressed and by_slot(ui.center,"hero_loadout_slot","weapon")!=null,"existing actual Hero equipment page")
	if not await _nav("city"):return
	var original:Dictionary=game.player["equipment"].duplicate(true)
	var rng:=RandomNumberGenerator.new();rng.seed=73519
	var legendary:Dictionary=B11Economy.generate_item(1,[0,0,0,0,100,0],rng,"QA generated city rarity fixture","helmet","warrior")
	var actor_copy:Dictionary=game.player.duplicate(true);B11Economy._assign_owned_id(actor_copy,legendary)
	legendary["upgrade"]=3
	check(legendary.get("slot")=="helmet" and legendary.get("rarity")==4,"actual generated legendary helmet fixture")
	var prior_focus:Button=by_slot(ui.left,"city_worn_slot","helmet");prior_focus.grab_focus()
	game.player["equipment"]["helmet"]=legendary;game.player["equipment"].erase("amulet")
	ui._refresh_live();await frames(3)
	check_cards(false)
	var focused:Button=by_slot(ui.left,"city_worn_slot","helmet")
	check(focused!=prior_focus and root.gui_get_focus_owner()==focused,"city worn keyboard target survives real live sidebar rebuild")
	check(by_slot(focused,"city_worn_grade","helmet").text.contains("Легендарная · +3") and by_slot(ui.left,"city_worn_name","amulet").text=="Пустой слот","legendary enchant and empty slot truthfully visible")
	await _raw("02-city-worn-fixture-grade")
	await keypress(KEY_ENTER)
	check(ui.current_tab=="hero" and ui.nav_buttons.hero.button_pressed,"actual focused worn shortcut keyboard activation")
	game.player["equipment"]=original;ui._refresh_live();await frames(3)
	if not await _nav("city"):return
	check_cards(true)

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
	game.save_path="user://q04_city_worn_isolated.save"
	if not check(game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new solo NPC world"):
		quit(1);return
	game.set_speed(0)
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):
		quit(1);return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	var before:Array=[game.rng.state,game.player.get("gold"),game.player.get("xp"),game.player.get("crystals"),game.player.get("equipment").duplicate(true),game.activity_data.get("receipts",[]).size()]
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await exercise(size)
	check(before==[game.rng.state,game.player.get("gold"),game.player.get("xp"),game.player.get("crystals"),game.player.get("equipment"),game.activity_data.get("receipts",[]).size()] and not FileAccess.file_exists(game.save_path),"navigation no RNG/resource spend; gear fixture restored; no save/receipt")
	check(image_count==4,"four native originals")
	print("ROLLING_SHELL_CITY_WORN_Q04_NATIVE ","PASS" if failures==0 else "FAIL"," checks=",checks," clicks=",clicks," failures=",failures," images=",image_count)
	quit(0 if failures==0 else 1)
