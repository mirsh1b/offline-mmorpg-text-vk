extends "res://tests/beta11_native_visual_qa.gd"
## Same actual seed, time and city as the accepted premium pilot. The only
## new decorative asset is the separately committed closed-chest composition.
const TREASURY="res://assets/art/generated/b12_city_treasury_card.webp"

func exercise(size:Vector2i)->void:
	await _resize(size)
	if not await _nav("city"):return
	var tiles:Array=metanodes(ui.center,"city_activity_route")
	var matches:Array=tiles.filter(func(tile):return tile.get_meta("city_activity_route")=="packs")
	var shop:Array=tiles.filter(func(tile):return tile.get_meta("city_activity_route")=="shop")
	if not check(tiles.size()==6 and matches.size()==1 and shop.size()==1,"exact city routes retained with one real treasury and market"):return
	var tile:Button=matches[0]
	var art:Array=metanodes(tile,"premium_city_treasury_art")
	if not check(art.size()==1 and art[0] is TextureRect and art[0].texture!=null,"actual dedicated treasury art mounted"):return
	var texture:TextureRect=art[0]
	check(texture.texture.resource_path==TREASURY and texture.texture.get_size()==Vector2(960,480) and texture.mouse_filter==Control.MOUSE_FILTER_IGNORE and texture.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_COVERED,"exact separate source asset and pointer-transparent original composition")
	check(tile.get_global_rect().encloses(texture.get_global_rect()) and ui.center_scroll.get_global_rect().encloses(tile.get_global_rect()) and metanodes(shop[0],"premium_city_treasury_art").is_empty(),"fully visible dedicated card only in treasury, not shop")
	var titles:Array=metanodes(tile,"premium_tile_title")
	check(titles.size()==1 and titles[0].text=="Сокровищница" and titles[0].get_theme_font("font").get_string_size(titles[0].text,HORIZONTAL_ALIGNMENT_LEFT,-1,titles[0].get_theme_font_size("font_size")).x<=titles[0].size.x+1,"actual native label still complete, no graphic text")
	await _raw("01-city-treasury")
	if not await press(tile,"actual treasury route"):return
	check(ui.current_tab=="packs" and ui.nav_buttons.packs.button_pressed and metanodes(ui.center,"premium_pack_id").size()==ui.Economy.pack_catalog().size(),"actual same pack catalog, no reward or purchase triggered")

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/") and capture_dir.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"isolated native display/profile"):
		quit(2);return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):
		quit(2);return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1;game.save_path="user://q04_treasury_isolated.save"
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
	check(before==W.digest([game.player,game.npcs,game.season_state,game.activity_data,game.rng.state]) and not FileAccess.file_exists(game.save_path),"navigation never alters loot, wallets, keys, ranks or RNG")
	check(image_count==2,"two matching raw native city frames")
	print("TREASURY_CARD_Q04_NATIVE ","PASS" if failures==0 else "FAIL"," checks=",checks," clicks=",clicks," failures=",failures," images=",image_count)
	quit(0 if failures==0 else 1)
