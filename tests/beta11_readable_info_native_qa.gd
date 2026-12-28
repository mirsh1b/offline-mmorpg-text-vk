extends "res://tests/beta11_native_visual_qa.gd"
## Focused successor only: four inherited unsupported circled-info glyphs
## replaced with visible text. The broad B11 UI PASS is not repeated.
const HELP_TEXT="ГС — оценка вещей · Мощь — оценка боя (детали)"

func _sans_supports(marker:Label,suffix:String)->bool:
	if not is_instance_valid(marker):return false
	var font:Font=marker.get_theme_font("font")
	if font==null:return false
	for i in suffix.length():
		if not font.has_char(suffix.unicode_at(i)):return false
	return true

func _labels_without_unsupported(node:Node)->bool:
	if node is Label and node.is_visible_in_tree() and node.text.contains("ⓘ"):return false
	for child in node.get_children():
		if not _labels_without_unsupported(child):return false
	return true

func _help()->void:
	var hint:Label=exact_label(ui.center,HELP_TEXT)
	check(is_instance_valid(hint) and _sans_supports(hint,"(детали)") and hint.tooltip_text==ui._rating_hint("gs")+"\n"+ui._rating_hint("power") and hint.mouse_filter==Control.MOUSE_FILTER_PASS,"actual readable GS/power help and original tooltip retained")

func _hero_labels()->void:
	if not await _nav("hero"):return
	_help()
	var found:int=0
	for card in metanodes(ui.center,"hero_loadout_slot"):
		var slot:String=str(card.get_meta("hero_loadout_slot"))
		var item:Dictionary=game.player.get("equipment",{}).get(slot,{})
		if item.is_empty():continue
		var name:String=str(item.get("name",""));var title:Label=exact_label(card,name+" · инфо")
		check(is_instance_valid(title) and _sans_supports(title," · инфо") and title.tooltip_text==ui._item_details(item) and title.mouse_filter==Control.MOUSE_FILTER_PASS,"actual equipped item "+slot+" exact name, visible readable info, original details tooltip")
		found+=1
	check(found>0 and _labels_without_unsupported(ui.center),"hero actual worn items and no unsupported circled info")
	await snapshot("hero_readable_info")

func _dungeon_labels()->void:
	if not await _nav("dungeon"):return
	var hints:Array=metanodes(ui.center,"dungeon_loot_hint")
	check(not hints.is_empty(),"actual stage hint controls present")
	for hint in hints:
		var number:int=int(hint.get_meta("dungeon_loot_hint"))
		var stage:Dictionary=ui.Combat.stage_info(ui.selected_dungeon,number,ui.selected_difficulty)
		var expected:String="%s зол. · %s опыта · трофей %.0f%% · ур. вещи %d · инфо"%[ui._fmt(stage.get("gold",0)),ui._fmt(stage.get("xp",0)),float(stage.get("loot_chance",0))*100.0,int(stage.get("loot_tier",1))]
		check(hint is Label and hint.text==expected and _sans_supports(hint," · инфо") and hint.tooltip_text==ui._dungeon_loot_hint(stage) and hint.mouse_filter==Control.MOUSE_FILTER_PASS,"actual canonical stage "+str(number)+" loot label and original probability tooltip")
	check(_labels_without_unsupported(ui.center),"dungeon visible text has no unsupported circled info")
	await snapshot("dungeon_readable_info")

func _profile_labels()->void:
	if not await _nav("guilds"):return
	if not await press(find_button(ui.center,"Открыть состав"),"actual existing guild roster"):return
	var member:Control=_control_meta(ui.center,"guild_public_actor_id")
	if not check(member!=null,"actual guild member control"):return
	var id:String=str(member.get_meta("guild_public_actor_id"))
	if not await press(member as Button,"actual public member gear profile"):return
	if not check(ui.current_tab=="profile" and ui.selected_profile==id and not game.get_actor(id).is_empty(),"exact existing actor profile selected"):return
	if ui.profile_section!="gear":
		if not await press(find_button(ui.center,"Экипировка и сравнение"),"actual profile gear subsection"):return
	check(ui.profile_section=="gear","actual profile comparison")
	_help()
	check(_labels_without_unsupported(ui.center),"profile readable detailed GS/power help")
	await snapshot("profile_readable_info")
	if await _nav("guilds") and not str(ui.guild_ui.public_guild_id).is_empty():
		await press(find_button(ui.center,"‹ Реестр"),"return actual guild catalogue")

func _done()->void:
	if is_instance_valid(game):game.save_enabled=false
	print("B11_GLYPH_NATIVE ","PASS" if failures==0 else "FAIL"," checks=",checks," clicks=",clicks," failures=",failures," originals=",image_count," source=",source_sha)
	quit(0 if failures==0 else 1)

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_B11_QA_XDG").simplify_path()
	if not check(expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/") and capture_dir.is_absolute_path() and source_sha.length()==40 and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"isolated exact native profile"):_done();return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone Game"):_done();return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1
	game.save_path="user://beta11_readable_info_fixture.save"
	if not check(game.create_character("QA Бета11",0,"warrior","QA Frontier","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new persistent world with no save"):_done();return
	game.set_speed(0)
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):_done();return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:
		await _resize(size);await _hero_labels();await _dungeon_labels();await _profile_labels()
	check(image_count==6 and not FileAccess.file_exists(game.save_path),"six actual focused originals, no fixture save")
	_done()
